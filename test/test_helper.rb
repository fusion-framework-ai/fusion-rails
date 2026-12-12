# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "active_support"
require "active_support/testing/autorun"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/inflections"
require "active_support/core_ext/string/output_safety"
require "pathname"
require "tmpdir"
require "erb"
require "json"
require "bigdecimal"

require "fusion_money"
require "fusion_classification"

# --- fusion-policy suite setup (ported verbatim) ------------------------------
require 'i18n'
require 'fusion_policy'
require 'fusion_policy/testing'

# Load the gem's shipped default, plus a test-only locale standing in for the
# vocabulary a consuming app would define.
I18n.load_path += Dir[File.expand_path('../config/locales/*.yml', __dir__)]
I18n.load_path += Dir[File.expand_path('locales/*.yml', __dir__)]
I18n.backend.load_translations
I18n.default_locale = :en
I18n.locale = :en

# --- App-defined role vocabulary (exactly as a consuming app's initializer) ---
ROLES = {
  manager: :manager?,
  senior_manager: :senior_manager?,
  finance: :finance?
}.freeze

ROLES.each do |role, predicate|
  FusionPolicy.define_check role,
                            ruby: ->(user) { user.public_send(predicate) },
                            sql: ->(user) { user.public_send(predicate) ? all : none }
end

# --- Plain-Ruby test subjects (no ActiveRecord; ruby side only) ---------------
Subscription = Struct.new(:active) do
  def active? = active
end

class User
  attr_accessor :name, :subscription, :playlists

  def initialize(name: 'user', admin: false, roles: [], subscription: nil, playlists: [])
    @name = name
    @admin = admin
    @roles = roles
    @subscription = subscription
    @playlists = playlists
  end

  def admin? = @admin
  def manager? = @roles.include?(:manager)
  def senior_manager? = @roles.include?(:senior_manager)
  def finance? = @roles.include?(:finance)
  def inspect = "#<User #{name}>"
end

# Owner-only — the simplest common shape.
class Note
  include FusionPolicy::Model

  attr_accessor :id, :owner

  def initialize(id: nil, owner: nil)
    @id = id
    @owner = owner
  end

  policy do
    visible_to     :owner
    editable_by    :owner
    destroyable_by :owner
  end
end

# Any-of lists, a custom verb, and the ruby/sql/reason escape hatch.
class Post
  include FusionPolicy::Model

  attr_accessor :id, :owner

  def initialize(id: nil, owner: nil)
    @id = id
    @owner = owner
  end

  policy do
    visible_to     :owner, :manager
    editable_by    :owner, :manager
    destroyable_by :owner, :admin

    publishable_by :manager

    exportable_by do
      ruby { |user| owner == user && user.subscription&.active? }
      sql  { |user| user } # not executed in the dependency-free suite
      reason 'You need an active subscription to export.'
    end
  end
end

# Field-level policies.
class SalaryRecord
  include FusionPolicy::Model

  attr_accessor :id, :owner, :amount, :notes

  def initialize(id: nil, owner: nil, amount: nil, notes: nil)
    @id = id
    @owner = owner
    @amount = amount
    @notes = notes
  end

  policy do
    visible_to     :finance, :owner
    destroyable_by :admin

    field(:amount) { visible_to :finance, :owner }
    field(:notes)  { visible_to :finance }
  end
end

# Empty block ⇒ default-deny.
class Locked
  include FusionPolicy::Model

  policy do # rubocop:disable Lint/EmptyBlock
  end
end

# Author-named owner, for the configurable owner_method test.
class Memo
  include FusionPolicy::Model

  attr_accessor :id, :author

  def initialize(id: nil, author: nil)
    @id = id
    @author = author
  end

  policy do
    visible_to :owner
  end
end

# Ownership as membership in a collection on the user, not a column on the
# record — a playlist is "mine" when the user's playlists include it.
class Playlist
  include FusionPolicy::Model

  attr_accessor :id

  def initialize(id: nil)
    @id = id
  end

  policy do
    owned_through :playlists
    visible_to     :owner
    editable_by    :owner
  end
end

# No policy block ⇒ unprotected, vanilla object; for_user never defined.
class AuditLog
  include FusionPolicy::Model

  attr_accessor :id
end

# Role hierarchy: gold ⊇ silver ⊇ bronze. Uses non-colliding role names so it
# doesn't redefine the built-in :admin atom other tests rely on.
class Tier
  include FusionPolicy::Model

  attr_accessor :rank

  def initialize(rank: "bronze")
    @rank = rank
  end

  role_hierarchy role: :rank, gold: %i[silver], silver: %i[bronze]
end

# A record whose visibility uses a hierarchical role atom.
class Vault
  include FusionPolicy::Model

  attr_accessor :id

  def initialize(id: nil)
    @id = id
  end

  policy do
    visible_to :silver # silver, or anything that inherits it (gold)
  end
end
