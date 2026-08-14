# frozen_string_literal: true

# This partition boots a minimal inline Rails application against local
# PostgreSQL — deliberately unlike the parent suite (active_support alone),
# because the engagement engine is a database capability and its executable spec
# needs one. The schema is loaded from the install generator's own migration
# template, so the template is verified by every run.

ENV["RAILS_ENV"] = "test"

require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_view/railtie"
require "action_cable/engine"
require "propshaft"
require "importmap-rails"
require "turbo-rails"
require "solid_queue"

require "fusion-rails"
require "fusion-agent"

class HarnessApp < Rails::Application
  config.load_defaults 8.0
  config.root = __dir__
  config.eager_load = false
  config.logger = ActiveSupport::Logger.new(IO::NULL)
  config.active_support.deprecation = :stderr
  config.active_job.queue_adapter = :test
  config.active_record.maintain_test_schema = false
  config.generators { |g| g.orm :active_record, primary_key_type: :uuid }

  config.active_storage.service = :test
  config.active_storage.service_configurations = {
    "test" => { "service" => "Disk", "root" => File.join(Dir.tmpdir, "fusion_agent_storage") }
  }

  config.fusion_agent.default_model = "claude-opus-5"
end

# Before boot: ruby_llm consults this when it mixes acts_as into ActiveRecord.
# Dummy keys pass provider config checks; VCR handles the real HTTP, and a real
# key still wins when recording.
RubyLLM.configure do |config|
  config.use_new_acts_as = true
  config.model_registry_class = "Fusion::Agent::LlmModel"
  config.default_model = "claude-opus-5"
  config.anthropic_api_key = ENV.fetch("ANTHROPIC_API_KEY", "test")
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", "test")
end

Rails.application.initialize!

# The host baseline the gem's classes assume.
class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
end

class ApplicationJob < ActiveJob::Base; end

# Turbo renders stream broadcasts through the host's ApplicationController.
class ApplicationController < ActionController::Base; end

database = { adapter: "postgresql", database: "fusion_agent_test",
             host: ENV.fetch("PGHOST", "localhost") }
begin
  ActiveRecord::Base.establish_connection(database)
  ActiveRecord::Base.connection.execute("SELECT 1")
rescue ActiveRecord::NoDatabaseError
  ActiveRecord::Tasks::DatabaseTasks.create(database.stringify_keys)
  ActiveRecord::Base.establish_connection(database)
end

# The schema, from the install generator's own migration template — evaluated
# fresh every run so the template cannot drift from the models unnoticed.
migration_template = File.expand_path(
  "../lib/generators/fusion_agent/install/templates/migration/create_fusion_agent_tables.rb.erb", __dir__)
eval ERB.new(File.read(migration_template)).result, binding, migration_template # rubocop:disable Security/Eval

ActiveRecord::Migration.verbose = false
ActiveRecord::Base.connection.tap do |connection|
  %w[ fusion_agent_engagement_change_proposals fusion_agent_engagement_conclusions
      fusion_agent_engagement_failures fusion_agent_tool_calls fusion_agent_token_spends
      fusion_agent_video_analyses fusion_agent_messages fusion_agent_engagements
      fusion_agent_llm_models
      active_storage_variant_records active_storage_attachments active_storage_blobs
      people users workspaces ].each do |table|
    connection.drop_table(table, if_exists: true, force: :cascade)
  end
end

CreateFusionAgentTables.migrate(:up)

# The harness's stand-ins for a host's domain: an engager, a cost centre, and a
# findable record — plus Active Storage for message attachments.
ActiveRecord::Schema.define do
  create_table :workspaces, id: :uuid do |t|
    t.string :name, null: false
    t.timestamps
  end

  create_table :users, id: :uuid do |t|
    t.string :email_address, null: false
    t.references :workspace, type: :uuid
    t.timestamps
  end

  create_table :people, id: :uuid do |t|
    t.string :name, null: false
    t.references :user, type: :uuid
    t.timestamps
  end

  create_table :active_storage_blobs, id: :uuid do |t|
    t.string :key, null: false
    t.string :filename, null: false
    t.string :content_type
    t.text :metadata
    t.string :service_name, null: false
    t.bigint :byte_size, null: false
    t.string :checksum
    t.datetime :created_at, null: false
    t.index [ :key ], unique: true
  end

  create_table :active_storage_attachments, id: :uuid do |t|
    t.string :name, null: false
    t.references :record, null: false, polymorphic: true, index: false, type: :uuid
    t.references :blob, null: false, type: :uuid
    t.datetime :created_at, null: false
    t.index [ :record_type, :record_id, :name, :blob_id ], name: :index_active_storage_attachments_uniqueness, unique: true
  end

  create_table :active_storage_variant_records, id: :uuid do |t|
    t.belongs_to :blob, null: false, index: false, type: :uuid
    t.string :variation_digest, null: false
    t.index [ :blob_id, :variation_digest ], name: :index_active_storage_variant_records_uniqueness, unique: true
  end
end

class Workspace < ApplicationRecord; end

class Person < ApplicationRecord
  include Fusion::Agent::VideoAnalyzable

  belongs_to :user, optional: true
end

class ChatAgent < Fusion::Agent::Base
  has_role "You are the harness's chat agent"
  has_job "answer briefly"
end

class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with ChatAgent

  belongs_to :workspace, optional: true

  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self
  def user = self
  def cost_center = workspace
end

# The app-wide seams, as a host's initializer would set them. Tool scoping here is
# ownership, standing in for fusion-policy's for_user: a grant reaches the
# engager's own records and nothing else.
Fusion::Agent.default_tool_scope = ->(engager, model) { model.where(user: engager.user) }

# The routes the broadcast partials name (retry buttons, composer targets) — drawn
# exactly as a host draws them, which keeps draw_routes itself under test.
Rails.application.routes.draw do
  Fusion::Agent.draw_routes(self)
end

require "rails/test_help"
require "vcr"

VCR.configure do |config|
  config.cassette_library_dir = File.expand_path("vcr_cassettes", __dir__)
  config.hook_into :webmock
  config.allow_http_connections_when_no_cassette = false

  # Keep secrets out of recorded cassettes.
  config.filter_sensitive_data("<OPENAI_API_KEY>") { ENV["OPENAI_API_KEY"] }
  config.filter_sensitive_data("<OPENAI_AUTHORIZATION>") do |interaction|
    interaction.request.headers["Authorization"]&.first
  end
  config.filter_sensitive_data("<ANTHROPIC_API_KEY>") { ENV["ANTHROPIC_API_KEY"] }
  config.filter_sensitive_data("<ANTHROPIC_API_KEY>") do |interaction|
    interaction.request.headers["x-api-key"]&.first
  end
  config.filter_sensitive_data("<GEMINI_API_KEY>") { ENV["GEMINI_API_KEY"] }
  config.filter_sensitive_data("<GEMINI_API_KEY>") do |interaction|
    interaction.request.headers["X-Goog-Api-Key"]&.first
  end
end

# The Gemini client reads its key from Rails config at call time; a dummy lets
# webmock-stubbed tests run with no credentials.
Rails.application.config.fusion_agent.gemini_api_key ||= "test"

module ActiveSupport
  class TestCase
    self.fixture_paths = [ File.expand_path("fixtures", __dir__) ]
    self.file_fixture_path = File.expand_path("fixtures/files", __dir__)
    fixtures :all

    # VCR hooks webmock but doesn't install its minitest reset hook, so
    # stubbed-request history would otherwise accumulate across tests and break
    # assert_requested counts.
    teardown { WebMock.reset! }
  end
end
