import Config

# OpenTelemetry SDK wiring.
#
# We use a batch span processor (don't block the agent loop on export) and
# the OTLP exporter. The actual collector endpoint is environment-dependent,
# so it's set in runtime.exs — this file only picks the pipeline shape, which
# is safe to decide at compile time.
config :opentelemetry,
  span_processor: :batch,
  traces_exporter: :otlp
