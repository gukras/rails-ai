# rails-ai

Small, **copy-paste-friendly** tools for working with AI in Ruby on Rails, by
[Gastón Krasny](https://github.com/gukras). Each tool is self-contained,
security-conscious, and tested — grab the files you need and drop them into your
own app.

> Built as a public, community-oriented collection. No API keys required to run
> the demo.

---

## Roadmap

Each tool is meant to be small, security-conscious, and copy-pasteable on its
own. Built / planned:

- [x] **`LlmLogger`** — provider-agnostic logging of LLM calls (model, latency,
      tokens, prompt/response, errors, metadata) with secret/PII redaction and a
      read-only dashboard.
- [ ] **Rate limiter / circuit breaker** — protect against a misbehaving or
      rate-limited LLM provider (back off, open the circuit, fail fast).
- [ ] **Token & cost estimator** — count tokens and estimate $ cost per model
      before/after a call.
- [ ] **Prompt template registry** — versioned, named prompt templates with
      variable interpolation.
- [ ] **Response cache** — cache identical prompts to cut latency and spend.
- [ ] **Streaming response helper** — stream LLM tokens to the browser over
      Turbo Streams / SSE.
- [ ] **PII scrubber** — standalone, reusable version of the logger's redactor.

Suggestions and PRs welcome — open an issue with the tool you'd like to see.

---

## Tools

### 1. `LlmLogger` — provider-agnostic LLM call logging

Wrap **any** LLM call (OpenAI, Anthropic, Cohere, a raw HTTP request, …) in a
block. The logger records, per call:

- model + provider + operation
- latency (wall-clock, ms)
- status (`success` / `error`) and the exception on failure
- token usage (prompt / completion / total)
- the prompt and response **(secrets & PII redacted, payloads truncated)**
- arbitrary metadata (also redacted)

It stays out of your way: the block's return value is returned untouched,
exceptions are re-raised after logging, and a logging failure never breaks the
request it's observing.

#### Usage

```ruby
result = LlmLogger.call(provider: "openai", model: "gpt-4o", operation: "chat",
                        prompt: messages, metadata: { user_id: current_user.id }) do |call|
  response = openai_client.chat(parameters: { model: "gpt-4o", messages: messages })

  call.response = response.dig("choices", 0, "message", "content")
  call.extract_usage(response) # best-effort token extraction (OpenAI & Anthropic shapes)
  response                     # whatever you return here is returned by LlmLogger.call
end
```

Anthropic works the same way — `extract_usage` understands
`input_tokens` / `output_tokens` too. For any other provider, just set the
token fields yourself:

```ruby
call.prompt_tokens     = resp[:usage][:in]
call.completion_tokens = resp[:usage][:out]
```

#### Files to copy

```
app/models/llm_call.rb                     # the record
app/services/llm_logger.rb                 # entry point + configuration
app/services/llm_logger/recorder.rb        # per-call state + persistence
app/services/llm_logger/redactor.rb        # secret / PII redaction
db/migrate/*_create_llm_calls.rb           # schema
```

#### Configuration

```ruby
# config/initializers/llm_logger.rb
LlmLogger.configure do |c|
  c.max_prompt_length   = 10_000   # truncate longer prompts
  c.max_response_length = 10_000
  c.capture_payloads    = true     # set false to store metrics only (no bodies)
end
```

#### Dashboard

A read-only dashboard ships at `/` (`LlmCallsController`): totals, success/error
counts, average latency, token sums, and per-call detail. It only reads — rows
are written exclusively through `LlmLogger`.

---

## Security

Logging LLM traffic is a common place to **accidentally leak secrets**. This
project treats that as a first-class concern:

- **Redaction before storage** — every prompt, response, error message and
  metadata value passes through `LlmLogger::Redactor` before hitting the DB. It
  masks provider API keys (`sk-…`, `ant-…`, AWS `AKIA…`, Google `AIza…`),
  `Bearer` tokens, JWTs, secrets in query strings (`?key=…`, `&access_token=…`),
  long high-entropy strings, and email addresses, and blanks the value of any
  key named like a secret (`api_key`, `password`, `authorization`, `token`, …).
- **Deep redaction of structured payloads** — when the prompt/response is an
  array or hash (e.g. OpenAI `messages`), redaction runs by key *and* value, so
  a secret hiding under `api_key:` is masked, not just secret-looking text.
- **Truncation** — prompts/responses are capped so a runaway payload can't bloat
  the table.
- **Opt-out of body capture** — set `capture_payloads = false` to keep only
  metrics.
- **Dashboard auth** — the dashboard exposes (redacted) prompts and metadata, so
  it supports HTTP Basic auth. Set `LLM_DASHBOARD_USER` and
  `LLM_DASHBOARD_PASSWORD` to enable it (constant-time credential comparison). It
  is left open only when unconfigured **and not in production** — in production
  an unconfigured dashboard refuses to serve, so a deploy can't silently leak
  the log.
- **Read-only web layer** — the dashboard has no create/update/destroy and uses
  parameterised scopes; user input never reaches raw SQL. Invalid filter values
  are ignored, not queried.
- **Output escaping** — all stored values are rendered through ERB's default
  HTML escaping.
- **Secrets never committed** — `.gitignore` excludes the SQLite databases,
  logs, `.env*` files and `config/master.key`.

> The redactor is a safety net, not a guarantee. The best practice is still to
> avoid sending secrets to your LLM provider in the first place.

---

## Getting started

```bash
bundle install
bin/rails db:setup   # create + migrate + seed demo data
bin/rails server
# open http://localhost:3000
```

Run the tests:

```bash
bin/rails test
```

## Stack

Ruby 3.3 · Rails 8.1 · SQLite · Minitest. No external services needed to run or
test the demo.

## Author

Created and maintained by **Gastón Krasny** — Ruby on Rails developer.

- GitHub: [@gukras](https://github.com/gukras)

If these Rails + AI tools are useful to you, a ⭐ on the repo is appreciated.

## License

MIT © Gastón Krasny.
