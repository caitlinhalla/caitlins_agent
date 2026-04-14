defmodule CaitlinsAgent.Agent do
  alias CaitlinsAgent.{Anthropic, Tools, ToolRunner}

  @max_depth 10

  @system_prompt """
  You are a helpful research assistant. You have access to web search, a calculator,
  and the ability to save notes. Use tools whenever they'd give a better answer than
  relying on your training data alone — especially for current events or precise math.
  Be concise. Cite URLs when you use search results.
  """

  def run(user_message) do
    IO.puts("\n🤖 Agent starting...\n")
    messages = [%{role: "user", content: user_message}]
    loop(messages, 0)
  end

  # --- Base case: model is done ---
  defp loop(messages, depth) when depth < @max_depth do
    case Anthropic.chat(messages, Tools.definitions(), @system_prompt) do
      {:ok, %{"stop_reason" => "end_turn", "content" => content}} ->
        final_text =
          content
          |> Enum.find(%{"text" => ""}, &(&1["type"] == "text"))
          |> Map.get("text")

        IO.puts("\n✅ Done.\n")
        {:ok, final_text}

      # --- Recursive case: model wants to call tools ---
      {:ok, %{"stop_reason" => "tool_use", "content" => content}} ->
        tool_calls = Enum.filter(content, &(&1["type"] == "tool_use"))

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
        IO.puts("❌ #{reason}")
        {:error, reason}
    end
  end

  defp loop(_messages, depth) do
    {:error, "Stopped after #{depth} tool-call rounds to prevent runaway loops."}
  end
end
