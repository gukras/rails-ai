# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class LlmLoggerTest < ActiveSupport::TestCase
  test "logs a successful call and returns the block result untouched" do
    result = LlmLogger.call(provider: "openai", model: "gpt-4o", operation: "chat") do |call|
      call.response = "hello"
      :the_block_result
    end

    assert_equal :the_block_result, result
    call = LlmCall.last
    assert_equal "success", call.status
    assert_equal "openai", call.provider
    assert_equal "chat", call.operation
    assert_equal "hello", call.response
    assert_not_nil call.duration_ms
  end

  test "logs an error, then re-raises the original exception" do
    error = assert_raises(RuntimeError) do
      LlmLogger.call(provider: "anthropic", model: "claude-opus-4") do |_call|
        raise "boom"
      end
    end
    assert_equal "boom", error.message

    call = LlmCall.last
    assert_equal "error", call.status
    assert_equal "RuntimeError", call.error_class
    assert_equal "boom", call.error_message
  end

  test "redacts secrets in prompt and metadata before persisting" do
    LlmLogger.call(
      provider: "openai", model: "gpt-4o",
      prompt: "my token sk-proj-ABCDEF0123456789ABCDEF",
      metadata: { api_key: "sk-live-secretsecretsecret", user_id: 1 }
    ) { |_c| "ok" }

    call = LlmCall.last
    refute_includes call.prompt, "ABCDEF0123456789"
    assert_equal LlmLogger::Redactor::MASK, call.metadata["api_key"]
    assert_equal 1, call.metadata["user_id"]
  end

  test "redacts secrets inside a structured (array/hash) prompt by key and value" do
    messages = [
      { "role" => "system", "content" => "You are helpful" },
      { "role" => "user", "content" => "call the api", "api_key" => "sk-live-shouldnotsurvive00" }
    ]
    LlmLogger.call(provider: "openai", model: "gpt-4o", prompt: messages) { |_c| "ok" }

    call = LlmCall.last
    refute_includes call.prompt, "shouldnotsurvive"          # masked by sensitive key name
    assert_includes call.prompt, "You are helpful"           # ordinary content preserved
  end

  test "extract_usage reads OpenAI-style usage" do
    LlmLogger.call(provider: "openai", model: "gpt-4o") do |call|
      call.extract_usage({ "usage" => { "prompt_tokens" => 5, "completion_tokens" => 7, "total_tokens" => 12 } })
      "ok"
    end
    call = LlmCall.last
    assert_equal 5, call.prompt_tokens
    assert_equal 12, call.total_tokens
  end

  test "extract_usage reads Anthropic-style usage and computes total" do
    LlmLogger.call(provider: "anthropic", model: "claude-opus-4") do |call|
      call.extract_usage({ "usage" => { "input_tokens" => 4, "output_tokens" => 6 } })
      "ok"
    end
    call = LlmCall.last
    assert_equal 4, call.prompt_tokens
    assert_equal 6, call.completion_tokens
    assert_equal 10, call.total_tokens
  end

  test "a persistence failure does not break the wrapped call" do
    LlmCall.stub(:create!, ->(*) { raise ActiveRecord::RecordInvalid.new(LlmCall.new) }) do
      result = LlmLogger.call(provider: "openai", model: "gpt-4o") { |_c| 123 }
      assert_equal 123, result # block result still returned; no exception bubbled up
    end
  end

  test "capture_payloads = false stores metrics but not bodies" do
    original = LlmLogger.configuration.capture_payloads
    LlmLogger.configuration.capture_payloads = false
    begin
      LlmLogger.call(provider: "openai", model: "gpt-4o", prompt: "secret prompt") do |call|
        call.response = "secret response"
        "ok"
      end
      call = LlmCall.last
      assert_nil call.prompt
      assert_nil call.response
      assert_equal "success", call.status
    ensure
      LlmLogger.configuration.capture_payloads = original
    end
  end
end
