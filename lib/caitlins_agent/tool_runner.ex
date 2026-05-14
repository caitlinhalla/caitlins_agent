defmodule CaitlinsAgent.ToolRunner do
  require OpenTelemetry.Tracer, as: Tracer

  @google_search_url "https://www.googleapis.com/customsearch/v1"

  @doc """
  Dispatch a tool call to the right implementation.
  Pattern match on the tool name to route.
  """

  def run("web_search", %{"query" => query}), do: web_search(query)
  def run("calculate", %{"expression" => expression}), do: calculate(expression)
  def run("save_note", %{"content" => content}), do: save_note(content)
  def run(name, _input), do: "Error: unknown tool '#{name}'"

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
    Tracer.with_span "tool.web_search", %{"search.query" => query} do
      api_key = System.fetch_env!("GOOGLE_API_KEY")
      cx = System.fetch_env!("GOOGLE_CSE_ID")

      case Req.get(@google_search_url,
             params: [
               key: api_key,
               cx: cx,
               q: query,
               # number of results (max 10 per request on free tier)
               num: 5
             ]
           ) do
        {:ok, %{status: 200, body: body}} ->
          items = Map.get(body, "items", [])
          Tracer.set_attributes(%{"search.result_count" => length(items)})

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
    Tracer.with_span "tool.calculate", %{
      attributes: %{"calc.expression" => expression}
    } do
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
          e -> "Error evaluating '#{expression}': #{Exception.message(e)}"
        end
      end
    end
  end

  # ---------------------------------------------------------------------------
  # save_note/1
  #
  # Appends to notes.txt in the current directory with a timestamp.
  # ---------------------------------------------------------------------------
  defp save_note(content) do
    Tracer.with_span "tool.save_note", %{
      attributes: %{"note.content_length" => String.length(content)}
    } do
      timestamp = DateTime.utc_now() |> DateTime.to_string()
      entry = "[#{timestamp}]\n#{content}\n---\n"

      case File.write("notes.txt", entry, [:append]) do
        :ok -> "Note saved to notes.txt."
        {:error, reason} -> "Failed to save note: #{:file.format_error(reason)}"
      end
    end
  end
end
