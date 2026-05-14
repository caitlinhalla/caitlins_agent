import Config

config :opentelemetry,
  resource: [
    service: %{
      name: "caitlins_agent",
      version: "0.1.0"
    }
  ]

config :opentelemetry_exporter,
  otlp_protocol: :grpc,
  # OTel Collector
  otlp_endpoint: "http://localhost:4317"
