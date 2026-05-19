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
    # Root span: one trace per user request. This is the span an on-call
    # engineer starts from — "is this request healthy, how long did it take
    # end to end, and how many tool-call rounds did it burn?"
    Tracer.with_span "agent.run" do
      Tracer.set_attributes(%{
        "agent.input.length" => String.length(user_message),
        "agent.max_depth" => @max_depth
      })

      IO.puts("\n🤖 Agent starting...\n")
      messages = [%{role: "user", content: user_message}]
      result = loop(messages, 0)

      case result do
        {:ok, text} ->
          Tracer.set_attributes(%{
            "agent.outcome" => "ok",
            "agent.output.length" => String.length(text || "")
          })

        {:error, reason} ->
          Tracer.set_attributes(%{"agent.outcome" => "error"})
          Tracer.set_status(OpenTelemetry.status(:error, to_string(reason)))
      end

      result
    end
  end

  # --- Base case: model is done ---
  defp loop(messages, depth) when depth < @max_depth do
    # One span per loop iteration. Spans nest by depth, which makes the
    # recursion (and exactly which round failed or stalled) visible in the
    # trace waterfall instead of being collapsed into one opaque call.
    Tracer.with_span "agent.turn" do
      Tracer.set_attributes(%{"agent.turn.depth" => depth})

      case Anthropic.chat(messages, Tools.definitions(), @system_prompt) do
        {:ok, %{"stop_reason" => "end_turn", "content" => content}} ->
          final_text =
            content
            |> Enum.find(%{"text" => ""}, &(&1["type"] == "text"))
            |> Map.get("text")

          Tracer.set_attributes(%{"agent.turn.stop_reason" => "end_turn"})
          IO.puts("\n✅ Done.\n")
          {:ok, final_text}

        # --- Recursive case: model wants to call tools ---
        {:ok, %{"stop_reason" => "tool_use", "content" => content}} ->
          tool_calls = Enum.filter(content, &(&1["type"] == "tool_use"))

          Tracer.set_attributes(%{
            "agent.turn.stop_reason" => "tool_use",
            "agent.turn.tool_calls" => length(tool_calls)
          })

          tool_results =
            Enum.map(tool_calls, fn call ->
              name = call["name"]
              input = call["input"]

              IO.puts("  🔧 #{name}(#{inspect(input)})")
              result = ToolRunner.run(name, input)

              IO.puts(
                "  ✓  #{String.slice(result, 0, 100)}#{if String.length(result) > 100, do: "...", else: ""}"
              )

              %{
                type: "tool_result",
                tool_use_id: call["id"],
                content: result
              }
            end)

          updated_messages =
            messages ++
              [
                %{role: "assistant", content: content},
                %{role: "user", content: tool_results}
              ]

          loop(updated_messages, depth + 1)

        {:error, reason} ->
          Tracer.set_attributes(%{"agent.turn.stop_reason" => "error"})
          Tracer.set_status(OpenTelemetry.status(:error, to_string(reason)))
          IO.puts("❌ #{reason}")
          {:error, reason}
      end
    end
  end

  defp loop(_messages, depth) do
    # Hitting the depth ceiling is a real failure mode (runaway tool loop or
    # a model that won't converge) and a silent cost spike. Make it loud:
    # an event on the active span so it's searchable, not just a return value.
    Tracer.add_event("agent.max_depth_reached", %{"agent.depth" => depth})
    {:error, "Stopped after #{depth} tool-call rounds to prevent runaway loops."}
  end
end
