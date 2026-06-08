# frozen_string_literal: true

require "test_helper"

class LlmCallsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @ok  = LlmCall.create!(provider: "openai", model: "gpt-4o", status: "success", duration_ms: 120, total_tokens: 50)
    @bad = LlmCall.create!(provider: "anthropic", model: "claude-opus-4", status: "error",
                           error_class: "RuntimeError", error_message: "boom")
  end

  test "index renders and lists calls" do
    get llm_calls_path
    assert_response :success
    assert_select "table.calls"
  end

  test "index filters by status using the model scope" do
    get llm_calls_path(status: "error")
    assert_response :success
    assert_match "claude-opus-4", response.body
  end

  test "index ignores an invalid status param instead of querying it" do
    get llm_calls_path(status: "'; DROP TABLE llm_calls; --")
    assert_response :success
    assert LlmCall.exists?(@ok.id) # table intact, param was not used in the query
  end

  test "show renders a single call" do
    get llm_call_path(@bad)
    assert_response :success
    assert_match "RuntimeError", response.body
  end

  test "is open when no dashboard credentials are configured (demo/dev)" do
    get llm_calls_path
    assert_response :success
  end

  test "requires HTTP Basic auth when credentials are configured" do
    with_dashboard_credentials("admin", "s3cret") do
      get llm_calls_path
      assert_response :unauthorized

      get llm_calls_path, headers: basic_auth("admin", "s3cret")
      assert_response :success

      get llm_calls_path, headers: basic_auth("admin", "wrong")
      assert_response :unauthorized
    end
  end

  private

  def with_dashboard_credentials(user, pass)
    ENV["LLM_DASHBOARD_USER"] = user
    ENV["LLM_DASHBOARD_PASSWORD"] = pass
    yield
  ensure
    ENV.delete("LLM_DASHBOARD_USER")
    ENV.delete("LLM_DASHBOARD_PASSWORD")
  end

  def basic_auth(user, pass)
    { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials(user, pass) }
  end
end
