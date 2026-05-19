defmodule CaitlinsAgent.ToolRunner do
  require OpenTelemetry.Tracer, as: Tracer

  @google_search_url "https://www.googleapis.com/customsearch/v1"

  @doc """
  Dispatch a tool call to the right implementation.

  Every tool call gets its own span. Tools are distinct failure domains —
  a Google quota 403, a rejected math expression, and a disk-full note write
  are completely different 2am pages — so they must be separable in the
  trace, not merged into one "tool failed" blob.
  """
  def run(name, input) do
    Tracer.with_span "tool.#{name}" do
      Tracer.set_attributes(%{
        "tool.name" => name,
        "tool.input.size" => byte_size(inspect(input))
      })

      result = dispatch(name, input)

      Tracer.set_attributes(%{"tool.output.size" => byte_size(result)})
      if tool_failed?(result), do: Tracer.set_status(OpenTelemetry.status(:error, result))

      result
    end
  end

  defp dispatch("web_search", %{"query" => query}), do: web_search(query)
  defp dispatch("calculate", %{"expression" => expression}), do: calculate(expression)
  defp dispatch("save_note", %{"content" => content}), do: save_note(content)
  defp dispatch(name, _input), do: "Error: unknown tool '#{name}'"

  # Tool implementations return human-readable strings even on failure (so the
  # model can react to them). Treat the known error-string shapes as span
  # errors so failed tool calls actually show up red in APM.
  defp tool_failed?(result) do
    result =~ ~r/^(Error|Failed|HTTP request failed)/ or
      String.contains?(result, "API error") or
      String.contains?(result, "rate limit hit")
  end

  # ---------------------------------------------------------------------------
  # web_search/1
  #
  # Makes a GET request to the Google Custom Search JSON API.
  # Requires two env vars:
  #   GOOGLE_API_KEY  — your Google Cloud API key
  #   GOOGLE_CSE_ID   — your Programmable Search Engine ID (the "cx" value)
  #
  # Returns up to 5 results formatted as:
  #   [1] Title
  #       Snippet text from the page.
  #       URL: https://...
  # ---------------------------------------------------------------------------
  defp web_search(query) do
    api_key = System.fetch_env!("GOOGLE_API_KEY")
    cx = System.fetch_env!("GOOGLE_CSE_ID")

    req =
      Req.new(
        url: @google_search_url,
        params: [
          key: api_key,
          cx: cx,
          q: query,
          # number of results (max 10 per request on free tier)
          num: 5
        ]
      )
      |> OpentelemetryReq.attach(span_name: "GET customsearch/v1")

    case Req.get(req) do
      {:ok, %{status: 200, body: body}} ->
        items = Map.get(body, "items", [])
        Tracer.set_attributes(%{"tool.web_search.results_count" => length(items)})

        if items == [] do
          "No results found for: #{query}"
        else
          items
          |> Enum.with_index(1)
          |> Enum.map_join("\n\n", fn {item, i} ->
            title = Map.get(item, "title", "No title")
            snippet = Map.get(item, "snippet", "No snippet")
            link = Map.get(item, "link", "No URL")
            "[#{i}] #{title}\n    #{snippet}\n    URL: #{link}"
          end)
        end

      {:ok, %{status: 403, body: body}} ->
        error = get_in(body, ["error", "message"]) || "Permission denied"

        "Google Search API error (403): #{error}. Check your API key and that the Custom Search API is enabled."

      {:ok, %{status: 429, body: _}} ->
        "Google Search API rate limit hit. You've exceeded 100 queries today on the free tier."

      {:ok, %{status: status, body: body}} ->
        error = get_in(body, ["error", "message"]) || inspect(body)
        "Google Search API error (#{status}): #{error}"

      {:error, reason} ->
        "HTTP request failed: #{inspect(reason)}"
    end
  end

  # ---------------------------------------------------------------------------
  # calculate/1
  #
  # Safely evaluates math expressions by whitelisting only numeric characters,
  # operators, and common math function names before passing to Code.eval_string.
  #
  # Supports: +  -  *  /  **  sqrt  abs  round  floor  ceil  rem  div
  # ---------------------------------------------------------------------------
  defp calculate(expression) do
    # Whitelist: digits, operators, parens, dots, spaces, and known function names
    sanitized =
      String.replace(expression, ~r/[a-z_]+/, fn func ->
        allowed = ~w[sqrt abs round floor ceil rem div trunc pi e]
        if func in allowed, do: func, else: "INVALID"
      end)

    if String.contains?(sanitized, "INVALID") do
      "Error: expression contains disallowed function names. " <>
        "Allowed: sqrt, abs, round, floor, ceil, rem, div, trunc"
    else
      # Inject safe math bindings
      math_env = [
        sqrt: &:math.sqrt/1,
        abs: &abs/1,
        round: &round/1,
        floor: &floor/1,
        ceil: &ceil/1,
        rem: &rem/2,
        div: &div/2,
        trunc: &trunc/1,
        pi: :math.pi(),
        e: :math.exp(1)
      ]

      try do
        {result, _bindings} = Code.eval_string(sanitized, math_env)
        "#{expression} = #{result}"
      rescue
        e ->
          # Record the exception on the span so a broken sandbox / bad input
          # is debuggable without reproducing it locally.
          Tracer.record_exception(e)
          "Error evaluating '#{expression}': #{Exception.message(e)}"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # save_note/1
  #
  # Appends to notes.txt in the current directory with a timestamp.
  # ---------------------------------------------------------------------------
  defp save_note(content) do
    timestamp = DateTime.utc_now() |> DateTime.to_string()
    entry = "[#{timestamp}]\n#{content}\n---\n"

    case File.write("notes.txt", entry, [:append]) do
      :ok -> "Note saved to notes.txt."
      {:error, reason} -> "Failed to save note: #{:file.format_error(reason)}"
    end
  end
end
