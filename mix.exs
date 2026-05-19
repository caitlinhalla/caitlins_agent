defmodule CaitlinsAgent.MixProject do
  use Mix.Project

  def project do
    [
      app: :caitlins_agent,
      version: "0.1.0",
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps()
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
      # OpenTelemetry: API + SDK + OTLP exporter, plus auto-instrumentation
      # for the Req HTTP client (covers the Anthropic and Google calls).
      {:opentelemetry_api, "~> 1.5"},
      {:opentelemetry, "~> 1.7"},
      {:opentelemetry_exporter, "~> 1.10"},
      {:opentelemetry_req, "~> 1.0"}
    ]
  end
end
