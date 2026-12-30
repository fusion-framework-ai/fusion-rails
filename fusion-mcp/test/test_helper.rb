# frozen_string_literal: true

# The suite runs in fusion-rails' own test application, test/dummy: a host as `fusion new`
# and the generators leave one, with the sign-in, the access tokens and the policies a
# tool call goes through. Its models declare no mcp:, because fusion-rails' suite boots
# it without this gem, so the models a client is offered are defined here.
require_relative "../../test/dummy_helper"

require "vcr"
require "webmock/minitest"
require "fusion_rails/testing/form_assertions"
require "fusion_rails/testing/link_assertions"
require "fusion_rails/testing/page_assertions"

VCR.configure do |config|
  config.cassette_library_dir = File.expand_path("vcr_cassettes", __dir__)
  config.hook_into :webmock
end

# Doorkeeper's tables, from the template bin/rails fusion_mcp:install renders.
oauth_template = File.expand_path("../lib/generators/fusion_mcp/install/templates/migration/create_oauth_tables.rb.tt", __dir__)
eval ERB.new(File.read(oauth_template)).result, binding, oauth_template # rubocop:disable Security/Eval
# The test application's tables have integer keys, whatever its generators would write.
CreateOauthTables.class_eval { def primary_and_foreign_key_types = [ :primary_key, :bigint ] }
CreateOauthTables.migrate(:up)

ActiveRecord::Schema.define do
  create_table :projects, force: true do |t|
    t.references :organization, null: false
    t.string :name, null: false
    t.string :status, null: false, default: "open"
    t.decimal :budget_amount, precision: 10, scale: 2
    t.string :budget_currency
    t.date :due_on
    t.timestamps
  end

  create_table :tasks, force: true do |t|
    t.references :project, null: false
    t.string :title, null: false
    t.boolean :done, null: false, default: false
    t.timestamps
  end

  create_table :sign_offs, force: true do |t|
    t.references :project, null: false
    t.timestamps
  end

  create_table :ledgers, force: true do |t|
    t.string :name, null: false
    t.string :account_number
    t.timestamps
  end
end

# Every action offered, and by an API of its own too.
class Project < ApplicationRecord
  belongs_to :organization
  has_many :tasks, dependent: :destroy
  has_many :sign_offs, dependent: :destroy

  enum :status, { open: "open", closed: "closed" }
  money :budget
  validates :name, presence: true

  policy everything: :member, destroyable_by: :admin
  scope :unsigned, -> { where.missing(:sign_offs) }

  def sign_off_allowed_for?(user) = user.admin?

  has_auto_controller key_attributes: [ :name, :status, :organization_id ], api: :simple,
    mcp: { only: %i[ index show create update destroy ] }
end

# Nested, read and written, and with no API of its own.
class Task < ApplicationRecord
  belongs_to :project
  validates :title, presence: true

  policy everything: :member

  has_nested_auto_controller Project, mcp: :read_write
end

# Nested and only created, under a project that has none yet.
class SignOff < ApplicationRecord
  belongs_to :project

  policy everything: :member

  has_nested_auto_controller Project, only: %i[ create ], permit: [], mcp: :write_only,
    parent_scope: ->(projects) { projects.unsigned }
end

# Read only, and for an admin alone.
class Ledger < ApplicationRecord
  policy everything: :admin

  has_auto_controller mcp: :read_only
end

# The sign-in layout, which fusion_user writes into an application.
ActionController::Base.prepend_view_path File.expand_path("app/views", __dir__)

Rails.application.routes.append { Fusion::Mcp.draw_routes(self) }
Rails.application.reload_routes!

module McpRequests
  # A client's request to the endpoint, and what the server answered.
  def mcp(method, token: @token, **params)
    post fusion_mcp_path, params: { jsonrpc: "2.0", id: 1, method: method, params: params.presence }.compact.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream",
        "Authorization" => ("Bearer #{token}" if token) }.compact
    response.parsed_body
  end

  def tool_names(**) = mcp("tools/list", **).dig("result", "tools").pluck("name")

  # The tool's answer, and whether the server marked it an error.
  def call_tool(name, token: @token, **arguments)
    result = mcp("tools/call", token: token, name: name, arguments: arguments).fetch("result")
    @tool_failed = result["isError"]
    JSON.parse(result.dig("content", 0, "text"))
  end

  def access_token(user, permission: :read)
    user.access_tokens.create!(name: "Claude", permission: permission).token
  end

  # A token as Doorkeeper issues one to a client the user signed in.
  def oauth_token(user, scopes: "read", resource: "https://www.example.com/mcp", **attributes)
    Doorkeeper::AccessToken.create!(application: claude_application, resource_owner_id: user.id, scopes: scopes,
      resource: resource, expires_in: 3600, **attributes).plaintext_token
  end

  # A client registered by hand, so no test fetches a metadata document.
  def claude_application
    Doorkeeper::Application.find_or_create_by!(uid: "claude") do |application|
      application.assign_attributes(name: "Claude", redirect_uri: "https://claude.example/callback", scopes: "read write", confidential: false)
    end
  end
end

ActionDispatch::IntegrationTest.include McpRequests
