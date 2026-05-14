defmodule CaitlinsAgent.Agent do
  alias CaitlinsAgent.{Anthropic, Tools, ToolRunner}

  require OpenTelemetry.Tracer, as: Tracer

  @max_depth 10

  @system_prompt """
  You are a helpful research assistant. You have access to web search, a calculator,
  and the ability to save notes. Use tools whenever they'd give a better answer than
  relying on your training data alone — especially for current events or precise math.
  Be concise. Cite URLs when you use search results.
  """

  def run(user_message) do
    Tracer.with_span "agent.run", %{
      attributes: %{
        "agent.model" => "claude-sonnet-4.6",
        "agent.prompt_length" => String.length(user_message)
      }
    } do
      messages = [%{role: "user", content: user_message}]
      loop(messages, 0)
    end
  end

  # --- Base case: model is done ---
  defp loop(messages, depth) when depth < @max_depth do
    Tracer.with_span "agent.loop_iteration", %{
      attributes: %{
        "agent.loop_depth" => depth,
        "agent.message_count" => length(messages)
      }
    } do
      case Anthropic.chat(messages, Tools.definitions(), @system_prompt) do
        {:ok, %{"stop_reason" => "end_turn", "content" => content}} ->
          Tracer.set_attributes(%{"agent.stop_reason" => "end_turn"})

          final_text =
            content
            |> Enum.find(%{"text" => ""}, &(&1["type"] == "text"))
            |> Map.get("text")

          {:ok, final_text}

        # --- Recursive case: model wants to call tools ---
        {:ok, %{"stop_reason" => "tool_use", "content" => content}} ->
          Tracer.set_attributes(%{
            "agent.stop_reason" => "tool_use",
            "agent.tool_call_count" => length(Enum.filter(content, &(&1["type"] == "tool_use")))
          })

          tool_calls = Enum.filter(content, &(&1["type"] == "tool_use"))

          tool_results =
            Enum.map(tool_calls, fn call ->
              name = call["name"]
              input = call["input"]

              Tracer.with_span "agent.tool_call", %{} do
                result = ToolRunner.run(name, input)

                Tracer.set_attributes(%{
                  "tool.result_size" => String.length(result),
                  "tool.result_is_error" => String.starts_with?(result, "Error")
                })

                %{
                  type: "tool_result",
                  tool_use_id: call["id"],
                  content: result
                }
              end
            end)

          updated_messages =
            messages ++
              [
                %{role: "assistant", content: content},
                %{role: "user", content: tool_results}
              ]

          loop(updated_messages, depth + 1)

        {:error, reason} ->
          Tracer.set_status(:error, reason)
          {:error, reason}
      end
    end
  end

  defp loop(_messages, depth) do
    {:error, "Stopped after #{depth} tool-call rounds to prevent runaway loops."}
  end
end
