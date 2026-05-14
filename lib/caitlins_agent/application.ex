defmodule CaitlinsAgent.Application do
  use Application

  def start(_type, _args) do
    # Note: OpentelemetryReq.attach/2 is called per-client in the Anthropic module,
    # not globally here. Each Req client needs to be instrumented individually.

    children = []
    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
