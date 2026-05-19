import Config

# Where to ship spans. The agent ALWAYS talks to a local OpenTelemetry
# Collector over OTLP/HTTP — never to Splunk directly. The collector decides
# the real destination (debug logs in dev, Splunk Observability Cloud in
# prod), so swapping backends never touches application code.
#
# Default points at the Docker collector from docker-compose.yml. Override
# with the standard OTEL_EXPORTER_OTLP_ENDPOINT in any other environment.
otlp_endpoint = System.get_env("OTEL_EXPORTER_OTLP_ENDPOINT", "http://localhost:4318")

config :opentelemetry_exporter,
  otlp_protocol: :http_protobuf,
  otlp_endpoint: otlp_endpoint

# Resource attributes describe *what is emitting* the telemetry. service.name
# is what you'll filter on in Splunk APM. deployment.environment separates dev
# traffic from prod so they don't pollute the same dashboards.
config :opentelemetry, :resource,
  service: %{name: "caitlins-agent", version: "0.1.0"},
  deployment: %{environment: System.get_env("DEPLOYMENT_ENVIRONMENT", "dev")}
