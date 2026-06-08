# frozen_string_literal: true

# A single logged LLM call. Rows are written by LlmLogger and are meant to be
# read-only afterwards (an audit/observability trail).
class LlmCall < ApplicationRecord
  STATUSES = %w[pending success error].freeze

  validates :provider, :model, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :successful, -> { where(status: "success") }
  scope :failed,     -> { where(status: "error") }
  scope :recent,     -> { order(created_at: :desc) }
  scope :for_provider, ->(provider) { where(provider: provider) }
  scope :for_model,    ->(model) { where(model: model) }

  def success?
    status == "success"
  end

  def failed?
    status == "error"
  end
end
