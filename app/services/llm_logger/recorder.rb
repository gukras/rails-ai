# frozen_string_literal: true

module LlmLogger
  # Mutable, in-memory holder for a single call. Yielded to the block so the
  # caller can attach a response and token counts. Knows how to redact itself
  # and persist into an LlmCall row.
  class Recorder
    attr_accessor :provider, :model, :operation, :prompt, :metadata,
                  :response, :status, :duration_ms,
                  :prompt_tokens, :completion_tokens, :total_tokens,
                  :error_class, :error_message

    def initialize(provider:, model:, operation: nil, prompt: nil, metadata: {})
      @provider  = provider
      @model     = model
      @operation = operation
      @prompt    = prompt
      @metadata  = metadata || {}
      @status    = "pending"
    end

    def record_error(exception)
      @status        = "error"
      @error_class   = exception.class.name
      @error_message = exception.message
    end

    # Best-effort token extraction for the common provider response shapes.
    # Safe to call with anything — unknown shapes simply leave tokens nil.
    # Handles OpenAI ({"usage" => {"prompt_tokens"=>..}}) and
    # Anthropic ({"usage" => {"input_tokens"=>.., "output_tokens"=>..}}).
    def extract_usage(response)
      usage = dig(response, "usage") || dig(response, :usage)
      return self unless usage

      self.prompt_tokens     = int(dig(usage, "prompt_tokens") || dig(usage, "input_tokens"))
      self.completion_tokens = int(dig(usage, "completion_tokens") || dig(usage, "output_tokens"))
      self.total_tokens      = int(dig(usage, "total_tokens"))
      if total_tokens.nil? && (prompt_tokens || completion_tokens)
        self.total_tokens = prompt_tokens.to_i + completion_tokens.to_i
      end
      self
    end

    # Redacts everything and writes the row. Never raises: a logging failure
    # must not break the request being logged.
    def persist!
      LlmCall.create!(attributes_for_record)
    rescue StandardError => e
      Rails.logger.error("[LlmLogger] failed to persist LLM call: #{e.class}: #{e.message}")
      nil
    end

    private

    def attributes_for_record
      config = LlmLogger.configuration
      {
        provider:          provider.to_s,
        model:             model.to_s,
        operation:         operation&.to_s,
        status:            status,
        duration_ms:       duration_ms,
        prompt_tokens:     prompt_tokens,
        completion_tokens: completion_tokens,
        total_tokens:      total_tokens,
        error_class:       error_class,
        error_message:     Redactor.redact_string(error_message, max_length: 2_000),
        prompt:            payload(prompt, config.max_prompt_length, config.capture_payloads),
        response:          payload(response, config.max_response_length, config.capture_payloads),
        metadata:          Redactor.redact_structure(metadata, max_length: 2_000)
      }
    end

    def payload(value, max_length, capture)
      return nil unless capture
      return nil if value.nil?

      if value.is_a?(String)
        Redactor.redact_string(value, max_length: max_length)
      else
        # Structured prompts/responses (e.g. OpenAI `messages`) get key-based
        # redaction too, so a secret hiding under an `api_key:` key is masked,
        # not just secret-looking values. Then serialise + cap the length.
        Redactor.truncate(Redactor.redact_structure(value).to_json, max_length)
      end
    end

    def dig(obj, key)
      return obj[key] if obj.respond_to?(:[]) && (obj.is_a?(Hash) || obj.is_a?(Array))

      obj.respond_to?(key) ? obj.public_send(key) : nil
    rescue StandardError
      nil
    end

    def int(value)
      value.nil? ? nil : Integer(value)
    rescue ArgumentError, TypeError
      nil
    end
  end
end
