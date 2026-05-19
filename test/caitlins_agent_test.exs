defmodule CaitlinsAgentTest do
  use ExUnit.Case

  # The old test asserted CaitlinsAgent.hello() == :world — a function that
  # has never existed in this codebase, so `mix test` was red before any of
  # this work. A broken suite can't verify "don't break existing behavior",
  # so this asserts the real public surface instead.
  test "exposes run/1 as the entry point, delegating to the Agent" do
    Code.ensure_loaded!(CaitlinsAgent)
    Code.ensure_loaded!(CaitlinsAgent.Agent)
    assert function_exported?(CaitlinsAgent, :run, 1)
    assert function_exported?(CaitlinsAgent.Agent, :run, 1)
  end
end
