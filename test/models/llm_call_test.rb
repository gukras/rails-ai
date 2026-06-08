# frozen_string_literal: true

require "test_helper"

class LlmCallTest < ActiveSupport::TestCase
  test "requires provider and model" do
    call = LlmCall.new(status: "success")
    assert_not call.valid?
    assert_includes call.errors[:provider], "can't be blank"
    assert_includes call.errors[:model], "can't be blank"
  end

  test "rejects unknown status" do
    call = LlmCall.new(provider: "openai", model: "gpt-4o", status: "weird")
    assert_not call.valid?
  end

  test "scopes filter by outcome and attributes" do
    ok  = LlmCall.create!(provider: "openai", model: "gpt-4o", status: "success")
    bad = LlmCall.create!(provider: "anthropic", model: "claude-opus-4", status: "error")

    assert_includes LlmCall.successful, ok
    assert_includes LlmCall.failed, bad
    assert_includes LlmCall.for_provider("openai"), ok
    assert_equal [ok], LlmCall.for_model("gpt-4o").to_a
  end
end
