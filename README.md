# CaitlinsAgent

A minimal AI agent built from scratch in Elixir — no frameworks, no SDKs, just HTTP requests and pattern matching.

The agent sends a message to the Anthropic Messages API, checks if the response asks for a tool call, executes the tool, sends the result back, and loops until the model is done. That's the entire agentic pattern.

## What this project demonstrates

- **Tool schemas**: JSON definitions that tell the model what tools exist and what inputs they accept (`CaitlinsAgent.Tools`)
- **Tool dispatch**: Pattern matching on tool names to route calls to real implementations (`CaitlinsAgent.ToolRunner`)
- **API integration**: Sending messages and tool results to the Anthropic Messages API over HTTP (`CaitlinsAgent.Anthropic`)
- **The agent loop**: A recursive function that keeps the conversation going until the model stops requesting tools (`CaitlinsAgent.Agent`)

## Tools included

| Tool | What it does |
|------|-------------|
| `web_search` | Queries the Google Custom Search API and returns formatted results |
| `calculate` | Safely evaluates math expressions using a whitelisted subset of Elixir |
| `save_note` | Appends timestamped text to a local `notes.txt` file |

## Setup

1. Install dependencies:

```bash
mix deps.get
```

2. Set environment variables:

```bash
export ANTHROPIC_API_KEY="your-api-key"
export GOOGLE_API_KEY="your-google-api-key"
export GOOGLE_CSE_ID="your-custom-search-engine-id"
```

3. Run it:

```bash
iex -S mix
CaitlinsAgent.run("What's the current Elixir version and what is 15% of 847?")
```

## Observability (OpenTelemetry → Splunk)

The agent is traced end-to-end with OpenTelemetry. It emits OTLP to a local
collector; the collector decides the destination, so dev and prod differ in
config only, never in code.

```bash
docker compose up -d        # start the local OTel collector
docker compose logs -f      # dev: every span printed here
iex -S mix                  # run the agent; traces flow automatically
```

- **Span tree:** `agent.run` → `agent.turn` (per loop round) → `llm.anthropic.chat`
  and `tool.<name>`, with auto-instrumented HTTP child spans for the Anthropic
  and Google calls.
- **Key signals:** per-turn latency, `gen_ai.usage.*` token counts, tool
  success/failure split by tool, and loop depth (including a
  `agent.max_depth_reached` event for runaway loops).
- **Prod:** the collector ships the same spans to Splunk Observability Cloud
  APM. `SPLUNK_ACCESS_TOKEN` (from `.env`) and `SPLUNK_REALM` (default `us1`)
  are read by the collector only — never logged, never committed.
- No prompt/response content is recorded as span data — metadata only.

## Project structure

```
lib/
├── caitlins_agent.ex              # Entry point — delegates to Agent
└── caitlins_agent/
    ├── tools.ex                   # Tool schemas (JSON sent to the API)
    ├── tool_runner.ex             # Tool implementations (actual side effects)
    ├── anthropic.ex               # HTTP client for the Messages API
    └── agent.ex                   # The agent loop
```
