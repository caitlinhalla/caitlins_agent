defmodule CaitlinsAgent do
  @moduledoc """
  Entry point. Run in iex:

      iex -S mix
      CaitlinsAgent.run("What's the current Elixir version and what is 15% of 847?")

  The agent will search Google, do the math, and return a real answer.
  """

  defdelegate run(prompt), to: CaitlinsAgent.Agent
end
