defmodule CaitlinsAgent.Anthropic do
  require OpenTelemetry.Tracer, as: Tracer

  @api_url "https://api.anthropic.com/v1/messages"
  @model "claude-sonnet-4-6"

  def chat(messages, tools \\ [], system \\ nil) do
    api_key = System.fetch_env!("ANTHROPIC_API_KEY")

    body =
      %{
        model: @model,
        max_tokens: 4096,
        tools: tools,
        messages: messages
      }
      |> then(fn b -> if system, do: Map.put(b, :system, system), else: b end)

    # The LLM call is the dominant latency in every turn and the top failure
    # source (rate limits, API errors, network). It gets its own client span
    # with GenAI semantic-convention attributes so token burn and finish
    # reasons are queryable. We do NOT record prompt/response content — only
    # metadata — to avoid leaking secrets/PII and blowing up cardinality.
    Tracer.with_span "llm.anthropic.chat", %{kind: :client} do
      Tracer.set_attributes(%{
        "gen_ai.system" => "anthropic",
        "gen_ai.operation.name" => "chat",
        "gen_ai.request.model" => @model,
        "gen_ai.request.max_tokens" => 4096,
        "gen_ai.request.messages_count" => length(messages),
        "gen_ai.request.tools_count" => length(tools)
      })

      req =
        Req.new(
          url: @api_url,
          json: body,
          headers: [
            {"x-api-key", api_key},
            {"anthropic-version", "2023-06-01"}
          ]
        )
        # Auto-instruments the actual HTTP request as a child span (DNS,
        # connect, status code) so you can tell "the API is slow" apart
        # from "the network is slow".
        |> OpentelemetryReq.attach(span_name: "POST /v1/messages")

      case Req.post(req) do
        {:ok, %{status: 200, body: response}} ->
          usage = Map.get(response, "usage", %{})

          Tracer.set_attributes(%{
            "gen_ai.response.model" => Map.get(response, "model"),
            "gen_ai.response.finish_reason" => Map.get(response, "stop_reason"),
            "gen_ai.usage.input_tokens" => Map.get(usage, "input_tokens"),
            "gen_ai.usage.output_tokens" => Map.get(usage, "output_tokens")
          })

          {:ok, response}

        {:ok, %{status: 429}} ->
          message = "Anthropic rate limit hit — try again in a moment."
          record_api_error(429, message)
          {:error, message}

        {:ok, %{status: status, body: body}} ->
          message = get_in(body, ["error", "message"]) || inspect(body)
          record_api_error(status, "Anthropic API error (#{status})")
          {:error, "Anthropic API error (#{status}): #{message}"}

        {:error, reason} ->
          Tracer.set_status(OpenTelemetry.status(:error, "HTTP request failed"))
          {:error, "HTTP request failed: #{inspect(reason)}"}
      end
    end
  end

  defp record_api_error(status, message) do
    Tracer.set_attributes(%{"http.response.status_code" => status})
    Tracer.set_status(OpenTelemetry.status(:error, message))
  end
end
