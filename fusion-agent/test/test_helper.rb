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

  config.fusion_agent.default_model = "claude-opus-5-5"

  # The harness's sign-in is kept in the session. Forgery protection is off, as in a
  # host's test environment, so a test can make the request a page's form would not.
  config.secret_key_base = "harness"
  config.session_store :cookie_store, key: "_harness_session"
  config.action_controller.allow_forgery_protection = false
end

# Dummy keys pass provider config checks; VCR handles the real HTTP, and a real
# key still wins when recording.
RubyLLM.configure do |config|
  config.default_model = "claude-opus-5-5"
  config.anthropic_api_key = ENV.fetch("ANTHROPIC_API_KEY", "test")
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", "test")
  config.gemini_api_key = ENV.fetch("GEMINI_API_KEY", "test")
  config.elevenlabs_api_key = ENV.fetch("ELEVENLABS_API_KEY", "test")
end

Rails.application.initialize!

# The host baseline the gem's classes assume.
class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
end

class ApplicationJob < ActiveJob::Base; end

# Turbo renders stream broadcasts through the host's ApplicationController, and the
# OAuth pages inherit from it for the host's sign-in, which the session stands in for.
class ApplicationController < ActionController::Base
  before_action { Current.user = User.find_by(id: session[:user_id]) }
end

# The harness's sign-in: a host's takes a password, and this takes the user.
class SessionsController < ApplicationController
  def create
    session[:user_id] = params.expect(:user_id)
    head :no_content
  end
end

database = { adapter: "postgresql", database: "fusion_agent_test",
             host: ENV.fetch("PGHOST", "localhost") }
begin
  ActiveRecord::Base.establish_connection(database)
  ActiveRecord::Base.connection.execute("SELECT 1")
rescue ActiveRecord::NoDatabaseError
  ActiveRecord::Tasks::DatabaseTasks.create(database.stringify_keys)
  ActiveRecord::Base.establish_connection(database)
end

# The schema, from the migration templates the install generator renders —
# RubyLLM's own for its six tables, this gem's for the agent tables — evaluated
# fresh every run so neither can drift from the models unnoticed.
require "generators/ruby_llm/generator_helpers"
ruby_llm_template = File.join(Gem.loaded_specs["ruby_llm"].full_gem_path,
  "lib/generators/ruby_llm/install/templates/create_ruby_llm_records_migration.rb.tt")
ruby_llm_helpers = Object.new.extend(RubyLLM::Generators::GeneratorHelpers)
eval ERB.new(File.read(ruby_llm_template), trim_mode: "-").result(ruby_llm_helpers.instance_eval { binding }), # rubocop:disable Security/Eval
  binding, ruby_llm_template
migration_template = File.expand_path(
  "../lib/generators/fusion_agent/install/templates/migration/create_fusion_agent_tables.rb.tt", __dir__)
eval ERB.new(File.read(migration_template)).result, binding, migration_template # rubocop:disable Security/Eval

ActiveRecord::Migration.verbose = false
ActiveRecord::Base.connection.tap do |connection|
  %w[ fusion_agent_engagement_change_proposals fusion_agent_engagement_conclusions
      fusion_agent_engagement_failures fusion_agent_messages fusion_agent_engagements
      ruby_llm_usages ruby_llm_tool_calls ruby_llm_batches ruby_llm_models
      ruby_llm_mcp_credentials ruby_llm_provider_files ruby_llm_queued_messages ruby_llm_chat_files
      active_storage_variant_records active_storage_attachments active_storage_blobs
      oauth_access_tokens oauth_access_grants oauth_applications
      people user_access_tokens users workspaces ].each do |table|
    connection.drop_table(table, if_exists: true, force: :cascade)
  end
end

CreateRubyLlmRecords.migrate(:up)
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
    t.string :role, null: false, default: "staff"
    t.references :workspace, type: :uuid
    t.datetime :deactivated_at
    t.timestamps
  end

  create_table :people, id: :uuid do |t|
    t.string :name, null: false
    t.references :user, type: :uuid
    t.timestamps
  end

  # As bin/rails generate fusion_user_access_token writes it.
  create_table :user_access_tokens, id: :uuid do |t|
    t.references :user, null: false, type: :uuid
    t.string :name, null: false
    t.string :permission, null: false, default: "read"
    t.string :token, null: false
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

# Doorkeeper's tables, from the template bin/rails fusion_agent:oauth renders. After
# the harness's own, as a signed-in client's token names a user.
oauth_template = File.expand_path(
  "../lib/generators/fusion_agent/oauth/templates/migration/create_oauth_tables.rb.tt", __dir__)
eval ERB.new(File.read(oauth_template)).result, binding, oauth_template # rubocop:disable Security/Eval
CreateOauthTables.migrate(:up)

class Workspace < ApplicationRecord; end

class FormAgent < Fusion::Agent::Base
  has_role "You fill in a form"
  has_job "answer in the form's shape"
  answers_with_schema type: "object", properties: { answer: { type: "string" } }
end

# A workspace as the record a form is filled in for: its conversation is with the form
# agent, whose answers are JSON, where a user's is with the chat agent.
class Questionnaire < ApplicationRecord
  self.table_name = "workspaces"
  include Fusion::Agent::Conversational
  converses_with FormAgent

  def user = nil
end

class Person < ApplicationRecord
  include Fusion::Agent::VideoAnalyzable

  belongs_to :user, optional: true
  # Where an analysis pins the frames its response asks for.
  has_many_attached :screenshots

  def cost_center = user&.workspace
end

class ChatAgent < Fusion::Agent::Base
  has_role "You are the harness's chat agent"
  has_job "answer briefly"
  uses_auto_tools :find_people, :show_person, :new_person, :edit_person
  uses_auto_tool :conclude_conversation, "End the conversation once the user has what they came for."
  offers_record_tools_over_mcp to: :staff
end

# A second agent, which a customer's client may use and a member of staff's may not.
class DirectoryAgent < Fusion::Agent::Base
  has_role "You are the harness's directory"
  has_job "look people up"
  uses_auto_tools :find_people, :show_person
  offers_record_tools_over_mcp "Look people up", to: :customer
end

class User < ApplicationRecord
  include Fusion::Agent::Conversational
  converses_with ChatAgent
  provides_agent_tool_crud_access_to :people

  belongs_to :workspace, optional: true
  has_many :access_tokens

  # Only staff have the session chat, as in a host whose customers sign in too.
  def conversation_visible_to?(viewer) = viewer == self && staff?
  def conversation_editable_by?(viewer) = viewer == self && staff?
  def staff? = role == "staff"
  # A host's roles also hold the roles below them; the harness's two do not.
  def has_role?(name) = role == name.to_s # rubocop:disable Naming/PredicatePrefix
  # As fusion_user writes it. Deactivating deletes a user's access tokens there, and
  # knows nothing of the tokens Doorkeeper keeps.
  def deactivated? = deactivated_at.present?
  def user = self
  def cost_center = workspace
end

# The host's signed-in user, and the token an API client signs in with, as
# fusion_user and fusion_user_access_token write them.
class Current < ActiveSupport::CurrentAttributes
  attribute :user
end

class User::AccessToken < ApplicationRecord
  belongs_to :user
  has_secure_token :token
end

# The app-wide answers, as a host's initializer would set them. Tool scoping here is
# ownership, standing in for fusion-policy's for_user: a grant reaches the
# engager's own records and nothing else.
Fusion::Agent.default_tool_scope = ->(engager, model) { model.where(user: engager.user) }

# The routes the broadcast partials name (retry buttons, composer targets) — drawn
# exactly as a host draws them, which keeps draw_routes itself under test — and the
# form routes the proposal tools point at.
Rails.application.routes.draw do
  Fusion::Agent.draw_routes(self)
  resources :people, only: %i[ show new edit ]
  resource :session, only: :create
  root to: "people#index"
end

require "rails/test_help"
require "fusion_system_tests/vcr"
# The page assertions a host's tests use, for the pages this gem serves.
require "fusion_rails/testing/form_assertions"
require "fusion_rails/testing/link_assertions"
require "fusion_rails/testing/page_assertions"

# A live dictation's token opens a socket on the account that asked for it, so a
# cassette holds a placeholder for it, as it does for a key.
VCR.configure do |config|
  config.filter_sensitive_data("<ELEVENLABS_SINGLE_USE_TOKEN>") do |interaction|
    interaction.response.body[/"token":\s*"([^"]+)"/, 1] if interaction.request.uri.include?("/single-use-token/")
  end
end

# RubyLLM's registry table, seeded once with the offered models — outside any test
# transaction, so no test finds it empty and triggers RubyLLM's catalogue dump.
Fusion::Agent.seed_model_registry

# Reading and writing the destination a generator test runs against, shared by
# every Rails::Generators::TestCase here.
module GeneratorDestinationHelpers
  private
    def read(path) = File.read(File.join(destination_root, path))

    def write(path, content)
      full = File.join(destination_root, path)
      FileUtils.mkdir_p File.dirname(full)
      File.write full, content
    end
end

module ActiveSupport
  class TestCase
    self.fixture_paths = [ File.expand_path("fixtures", __dir__) ]
    self.file_fixture_path = File.expand_path("fixtures/files", __dir__)
    fixtures :all
  end
end
