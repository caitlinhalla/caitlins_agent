defmodule CaitlinsAgent.Tools do
  @doc """
  Returns the list of tool definitions to send to the Anthropic API.
  The model uses `description` to decide when to call a tool -
  be specific about the use case, not just what the tool does.
  """

  def definitions do
    [
      %{
        name: "web_search",
        description:
          "Search the web for current information on a topic. Use this when you need facts, recent events, or anything you're not certain about.",
        input_schema: %{
          type: "object",
          properties: %{
            query: %{
              type: "string",
              description: "The search query to look up"
            }
          },
          required: ["query"]
        }
      },
      %{
        name: "calculate",
        description:
          "Evaluate a mathematical expression. Use this for any arithmetic, percentages, or numerical calculations.",
        input_schema: %{
          type: "object",
          properties: %{
            expression: %{
              type: "string",
              description: "A math expression, e.g. '(42 * 1.15) / 3'"
            }
          },
          required: ["expression"]
        }
      },
      %{
        name: "save_note",
        description: "Save important information to a notes file for later reference.",
        input_schema: %{
          type: "object",
          properties: %{
            content: %{
              type: "string",
              description: "The text to save as a note"
            }
          },
          required: ["content"]
        }
      }
    ]
  end
end
