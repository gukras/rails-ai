# frozen_string_literal: true

# Read-only observability dashboard for logged LLM calls.
#
# Intentionally has no create/update/destroy: rows are written by LlmLogger,
# never by the web layer. Filtering uses the model scopes (parameterised
# queries) so user input never reaches raw SQL.
class LlmCallsController < ApplicationController
  # The dashboard exposes (redacted) prompts, responses and metadata. Protect it
  # with HTTP Basic auth whenever credentials are configured. In production we
  # refuse to serve it unprotected, so a deploy can't silently leak the log.
  before_action :authenticate_dashboard!

  def index
    @calls = LlmCall.recent
    @calls = @calls.for_provider(params[:provider]) if params[:provider].present?
    @calls = @calls.where(status: params[:status]) if LlmCall::STATUSES.include?(params[:status])
    @calls = @calls.limit(200)

    @providers = LlmCall.distinct.pluck(:provider).compact.sort
    @stats = {
      total:     LlmCall.count,
      success:   LlmCall.successful.count,
      failed:    LlmCall.failed.count,
      avg_ms:    LlmCall.where.not(duration_ms: nil).average(:duration_ms)&.round,
      tokens:    LlmCall.sum(:total_tokens)
    }
  end

  def show
    @call = LlmCall.find(params[:id])
  end

  private

  # Opt-in HTTP Basic auth. Set LLM_DASHBOARD_USER + LLM_DASHBOARD_PASSWORD to
  # enable it. Left open only when unconfigured AND not in production, so the
  # local demo "just works" but a real deploy can never expose the log by
  # accident.
  def authenticate_dashboard!
    user = ENV["LLM_DASHBOARD_USER"]
    pass = ENV["LLM_DASHBOARD_PASSWORD"]

    if user.blank? || pass.blank?
      return unless Rails.env.production?

      render plain: "LLM dashboard is disabled: set LLM_DASHBOARD_USER and " \
                    "LLM_DASHBOARD_PASSWORD to enable it.", status: :forbidden
      return
    end

    authenticate_or_request_with_http_basic("LLM Dashboard") do |u, p|
      # Constant-time comparison to avoid leaking credentials via timing.
      ActiveSupport::SecurityUtils.secure_compare(u.to_s, user) &
        ActiveSupport::SecurityUtils.secure_compare(p.to_s, pass)
    end
  end
end
