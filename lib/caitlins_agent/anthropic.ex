defmodule CaitlinsAgent.Anthropic do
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

    case Req.post(@api_url,
           json: body,
           headers: [
             {"x-api-key", api_key},
             {"anthropic-version", "2023-06-01"}
           ]
         ) do
      {:ok, %{status: 200, body: response}} ->
        {:ok, response}

      {:ok, %{status: 429}} ->
        {:error, "Anthropic rate limit hit — try again in a moment."}

      {:ok, %{status: status, body: body}} ->
        message = get_in(body, ["error", "message"]) || inspect(body)
        {:error, "Anthropic API error (#{status}): #{message}"}

      {:error, reason} ->
        {:error, "HTTP request failed: #{inspect(reason)}"}
    end
  end
end
