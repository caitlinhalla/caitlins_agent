defmodule CaitlinsAgentTest do
  use ExUnit.Case
  doctest CaitlinsAgent

  test "greets the world" do
    assert CaitlinsAgent.hello() == :world
  end
end
