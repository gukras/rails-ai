# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_06_08_163200) do
  create_table "llm_calls", force: :cascade do |t|
    t.integer "completion_tokens"
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.string "error_class"
    t.text "error_message"
    t.json "metadata", default: {}, null: false
    t.string "model", null: false
    t.string "operation"
    t.text "prompt"
    t.integer "prompt_tokens"
    t.string "provider", null: false
    t.text "response"
    t.string "status", default: "pending", null: false
    t.integer "total_tokens"
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_llm_calls_on_created_at"
    t.index ["model"], name: "index_llm_calls_on_model"
    t.index ["provider"], name: "index_llm_calls_on_provider"
    t.index ["status"], name: "index_llm_calls_on_status"
  end
end
