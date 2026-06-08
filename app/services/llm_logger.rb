# frozen_string_literal: true

# LlmLogger — provider-agnostic logging for LLM calls.
#
# Wrap any LLM call in a block. The logger measures latency, records the
# outcome (success/error), captures tokens + payloads, redacts secrets/PII,
# and stores a row in `llm_calls`. It works with ANY client (OpenAI,
# Anthropic, Cohere, a raw HTTP call, ...) because you stay in control of the
# request inside the block.
#
#   result = LlmLogger.call(provider: "openai", model: "gpt-4o", prompt: messages) do |call|
#     response = client.chat(parameters: { model: "gpt-4o", messages: messages })
#     call.response = response.dig("choices", 0, "message", "content")
#     call.extract_usage(response) # best-effort token extraction
#     response
#   end
#
# Guarantees:
#   * Logging never changes your control flow — the block's return value is
#     returned untouched, and exceptions are re-raised after being logged.
#   * A failure to persist the log is swallowed (and reported to Rails.logger)
#     so observability never takes down the request it is observing.
#   * Nothing is written to the DB before passing through the Redactor.
module LlmLogger
  class Configuration
    # Hard caps so a runaway prompt/response can't bloat the table.
    attr_accessor :max_prompt_length, :max_response_length

    # Set to false to stop storing prompt/response bodies entirely
    # (keep only metrics) for stricter privacy requirements.
    attr_accessor :capture_payloads

    def initialize
      @max_prompt_length   = 10_000
      @max_response_length = 10_000
      @capture_payloads    = true
    end
  end

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield configuration
    end

    # Logs the wrapped LLM call. See file header for usage.
    def call(provider:, model:, operation: nil, prompt: nil, metadata: {})
      recorder = Recorder.new(
        provider: provider, model: model, operation: operation,
        prompt: prompt, metadata: metadata
      )
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        result = yield recorder
        recorder.status = "success"
        result
      rescue StandardError => e
        recorder.record_error(e)
        raise
      ensure
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        recorder.duration_ms = (elapsed * 1000).round
        recorder.persist!
      end
    end
  end
end
