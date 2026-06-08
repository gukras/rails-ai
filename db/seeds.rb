# frozen_string_literal: true

# Demo data so the dashboard isn't empty on a fresh clone.
# Run with: bin/rails db:seed
#
# These rows are generated *through* LlmLogger so they also demonstrate the
# redaction + token extraction behaviour.

if LlmCall.exists?
  puts "llm_calls already populated (#{LlmCall.count} rows) — skipping seeds."
else
  samples = [
    { provider: "openai", model: "gpt-4o", operation: "chat",
      prompt: "Summarise the quarterly report", reply: "Revenue grew 12% QoQ...",
      usage: { "prompt_tokens" => 320, "completion_tokens" => 88, "total_tokens" => 408 } },
    { provider: "anthropic", model: "claude-opus-4", operation: "chat",
      prompt: "Write a haiku about Ruby", reply: "Gems shimmer at dusk / blocks yield to the morning sun / rails carry us home",
      usage: { "input_tokens" => 18, "output_tokens" => 24 } },
    { provider: "openai", model: "text-embedding-3-small", operation: "embedding",
      prompt: "vectorise this paragraph", reply: "[0.01, -0.22, ...]",
      usage: { "prompt_tokens" => 14, "total_tokens" => 14 } }
  ]

  samples.each do |s|
    LlmLogger.call(provider: s[:provider], model: s[:model], operation: s[:operation],
                   prompt: s[:prompt], metadata: { source: "seed", request_id: "req_#{SecureRandom.hex(4)}" }) do |call|
      call.response = s[:reply]
      call.extract_usage("usage" => s[:usage])
      s[:reply]
    end
  end

  # One failed call to show the error path in the dashboard.
  begin
    LlmLogger.call(provider: "openai", model: "gpt-4o", operation: "chat",
                   prompt: "this one will fail", metadata: { source: "seed" }) do |_call|
      raise "rate_limit_exceeded: too many requests"
    end
  rescue StandardError
    # swallowed: we only wanted the logged row
  end

  puts "Seeded #{LlmCall.count} demo LLM calls."
end
