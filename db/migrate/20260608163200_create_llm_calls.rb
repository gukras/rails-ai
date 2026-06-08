class CreateLlmCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :llm_calls do |t|
      # What was called
      t.string  :provider, null: false              # e.g. "openai", "anthropic"
      t.string  :model,    null: false              # e.g. "gpt-4o", "claude-opus-4"
      t.string  :operation                          # optional: "chat", "embedding", "summarize"...

      # Outcome
      t.string  :status,      null: false, default: "pending" # pending | success | error
      t.integer :duration_ms                                  # wall-clock latency
      t.string  :error_class                                  # exception class on failure
      t.text    :error_message                                # redacted exception message

      # Token accounting (nullable: not every provider reports them)
      t.integer :prompt_tokens
      t.integer :completion_tokens
      t.integer :total_tokens

      # Payloads (redacted + truncated before write)
      t.text :prompt
      t.text :response

      # Anything else the caller wants to attach (redacted JSON)
      t.json :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :llm_calls, :provider
    add_index :llm_calls, :model
    add_index :llm_calls, :status
    add_index :llm_calls, :created_at
  end
end
