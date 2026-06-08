# frozen_string_literal: true

module LlmLogger
  # Removes secrets and obvious PII from anything before it is persisted.
  #
  # The logger NEVER stores raw payloads. Everything (prompt, response, error
  # message, metadata) is passed through here first. The goal is defence in
  # depth: even if a caller accidentally sends an API key inside a prompt, it
  # should not end up in the database.
  #
  # This is intentionally conservative and pattern-based. It will not catch
  # every possible secret, so do not treat it as a substitute for not logging
  # sensitive data in the first place — it is a safety net, not a guarantee.
  module Redactor
    MASK = "[REDACTED]"

    # Keys whose VALUE is always masked, regardless of its content.
    # Matched case-insensitively as a substring of the key name.
    SENSITIVE_KEY_PATTERNS = %w[
      api_key apikey authorization auth_token access_token refresh_token
      secret password passwd token bearer credential private_key
      cookie session ssn credit_card card_number cvv
    ].freeze

    # Value patterns that look like secrets/PII anywhere inside a string.
    # Order matters: more specific patterns run before the generic catch-all.
    VALUE_PATTERNS = [
      # Secrets passed in a query string: ?key=..., &api_key=..., &access_token=...
      /([?&](?:api[_-]?key|key|access[_-]?token|token|secret)=)[^&\s"']+/i,
      # Provider-style API keys: sk-..., sk-proj-..., anthropic ant-..., etc.
      /\bsk-(?:proj|ant|live|test)-[A-Za-z0-9_\-]{16,}\b/,
      /\b(?:sk|pk|rk|ak)-[A-Za-z0-9_\-]{16,}\b/,
      # Google API keys (AIza...)
      /\bAIza[0-9A-Za-z_\-]{35}\b/,
      # JWTs (header.payload.signature)
      /\beyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\b/,
      # "Authorization: Bearer xxx" style tokens
      /\bBearer\s+[A-Za-z0-9._\-]+/i,
      # AWS access key id
      /\bAKIA[0-9A-Z]{16}\b/,
      # Generic long high-entropy hex/base64-ish tokens (>= 32 chars)
      /\b[A-Za-z0-9_\-]{32,}\b/,
      # Email addresses (PII)
      /\b[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}\b/i
    ].freeze

    module_function

    # Redact and (optionally) truncate a free-text string.
    def redact_string(value, max_length: nil)
      return value unless value.is_a?(String)

      clean = value.dup
      VALUE_PATTERNS.each { |pattern| clean.gsub!(pattern, MASK) }
      truncate(clean, max_length)
    end

    # Recursively redact a hash/array structure. Keys matching a sensitive
    # pattern have their entire value masked; everything else is scanned for
    # secret-looking values.
    def redact_structure(value, max_length: nil)
      case value
      when Hash
        value.each_with_object({}) do |(k, v), acc|
          acc[k] = sensitive_key?(k) ? MASK : redact_structure(v, max_length: max_length)
        end
      when Array
        value.map { |v| redact_structure(v, max_length: max_length) }
      when String
        redact_string(value, max_length: max_length)
      else
        value
      end
    end

    def sensitive_key?(key)
      name = key.to_s.downcase
      SENSITIVE_KEY_PATTERNS.any? { |p| name.include?(p) }
    end

    def truncate(string, max_length)
      return string if max_length.nil? || string.length <= max_length

      "#{string[0, max_length]}… [truncated #{string.length - max_length} chars]"
    end
  end
end
