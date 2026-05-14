defmodule CaitlinsAgent.Anthropic do
  require OpenTelemetry.Tracer, as: Tracer

  @api_url "https://api.anthropic.com/v1/messages"
  @model "claude-sonnet-4-6"

  def chat(messages, tools \\ [], system \\ nil) do
    Tracer.with_span "antropic.chat", %{
      attributes: %{
        "llm.model" => @model,
        "llm.message_count" => length(messages),
        "llm.max_tokens" => 4096
      }
    } do
      api_key = System.fetch_env!("ANTHROPIC_API_KEY")

      body =
        %{
          model: @model,
          max_tokens: 4096,
          tools: tools,
          messages: messages
        }
        |> then(fn b -> if system, do: Map.put(b, :system, system), else: b end)

      # Create Req client with OpenTelemetry instrumentation
      client =
        Req.new()
        |> OpentelemetryReq.attach(no_path_params: true)

      case Req.post(client, url: @api_url,
             json: body,
             headers: [
               {"x-api-key", api_key},
               {"anthropic-version", "2023-06-01"}
             ]
           ) do
        {:ok, %{status: 200, body: response}} ->
          usage = Map.get(response, "usage", %{})

          Tracer.set_attributes(%{
            "llm.usage.input_tokens" => Map.get(usage, "input_tokens", 0),
            "llm.usage.output_tokens" => Map.get(usage, "output_tokens", 0),
            "llm.stop_reason" => Map.get(response, "stop_reason", "unknown")
          })

          {:ok, response}

        {:ok, %{status: 429}} ->
          Tracer.set_status(:error, "rate_limited")
          {:error, "Anthropic rate limit hit — try again in a moment."}

        {:ok, %{status: status, body: body}} ->
          Tracer.set_status(:error, "http_#{status}")
          message = get_in(body, ["error", "message"]) || inspect(body)
          {:error, "Anthropic API error (#{status}): #{message}"}

        {:error, reason} ->
          Tracer.set_status(:error, inspect(reason))
          {:error, "HTTP request failed: #{inspect(reason)}"}
      end
    end
  end
end
