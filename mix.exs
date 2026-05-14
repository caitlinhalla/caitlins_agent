defmodule CaitlinsAgent.MixProject do
  use Mix.Project

  def project do
    [
      app: :caitlins_agent,
      version: "0.1.0",
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      # Tell Mix this is an OTP application with a specific callback module
      mod: {CaitlinsAgent.Application, []}
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:req, "~> 0.5"},
      {:jason, "~> 1.4"},

      # OpenTelemetry Core
      {:opentelemetry, "~> 1.4"},
      {:opentelemetry_api, "~> 1.4"},
      {:opentelemetry_exporter, "~> 1.7"},

      # Auto-instrumentation for Req HTTP calls
      {:opentelemetry_req, "~> 0.1"}
    ]
  end
end
