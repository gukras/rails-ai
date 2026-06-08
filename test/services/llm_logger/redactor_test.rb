# frozen_string_literal: true

require "test_helper"

module LlmLogger
  class RedactorTest < ActiveSupport::TestCase
    test "masks provider-style api keys in free text" do
      out = Redactor.redact_string("here is sk-proj-ABCDEF0123456789ABCDEF go")
      assert_includes out, Redactor::MASK
      refute_includes out, "ABCDEF0123456789"
    end

    test "masks bearer tokens and emails" do
      out = Redactor.redact_string("Authorization: Bearer abc.def.ghi for jane@example.com")
      refute_includes out, "jane@example.com"
      refute_includes out, "abc.def.ghi"
    end

    test "masks secrets passed in a query string" do
      out = Redactor.redact_string("GET https://api.example.com/v1?key=AIzaSyD-secret123&q=hi")
      refute_includes out, "AIzaSyD-secret123"
    end

    test "masks google api keys and JWTs" do
      google = Redactor.redact_string("AIzaSyA1234567890123456789012345678901234")
      assert_includes google, Redactor::MASK

      jwt = "eyJhbGciOiJIUzI1Ni"
      out = Redactor.redact_string("token #{jwt}.eyJzdWIiOiIxMjM0.SflKxwRJSMeKKF2QT4")
      refute_includes out, jwt
    end

    test "masks values of sensitive keys regardless of content" do
      out = Redactor.redact_structure({ "password" => "hunter2", "user_id" => 7 })
      assert_equal Redactor::MASK, out["password"]
      assert_equal 7, out["user_id"]
    end

    test "matches sensitive keys case-insensitively and as substrings" do
      out = Redactor.redact_structure({ "OPENAI_API_KEY" => "sk-x", "access_token" => "y" })
      assert_equal Redactor::MASK, out["OPENAI_API_KEY"]
      assert_equal Redactor::MASK, out["access_token"]
    end

    test "recurses into nested hashes and arrays" do
      out = Redactor.redact_structure({ "msgs" => [{ "secret" => "s", "ok" => "v" }] })
      assert_equal Redactor::MASK, out["msgs"][0]["secret"]
      assert_equal "v", out["msgs"][0]["ok"]
    end

    test "truncates strings longer than max_length" do
      input = "ab " * 50 # 150 chars, no secret-looking tokens
      out = Redactor.redact_string(input, max_length: 10)
      assert_includes out, "truncated #{input.length - 10} chars"
      assert out.length < input.length
    end

    test "leaves non-string scalars untouched" do
      assert_equal 42, Redactor.redact_structure(42)
      assert_nil Redactor.redact_structure(nil)
    end
  end
end
