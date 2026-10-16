# frozen_string_literal: true

require 'test_helper'

class ModelTest < ActiveSupport::TestCase
  setup do
    @owner      = User.new(name: 'owner')
    @manager    = User.new(name: 'manager', roles: [:manager])
    @admin      = User.new(name: 'admin', admin: true)
    @finance    = User.new(name: 'finance', roles: [:finance])
    @stranger   = User.new(name: 'stranger')
    @subscriber = User.new(name: 'subscriber', subscription: Subscription.new(true))
  end

  test 'owner atom grants only the owner' do
    note = Note.new(owner: @owner)

    assert note.visible_to?(@owner)
    assert note.editable_by?(@owner)
    assert note.destroyable_by?(@owner)
    refute note.visible_to?(@stranger)
    refute note.editable_by?(@stranger)
  end

  test 'everything: grants every standard verb, and a verb beside it wins wherever it is written' do
    shared = Class.new do
      include FusionPolicy::Model
      attr_accessor :owner

      policy destroyable_by: :admin, everything: :owner
    end
    note = shared.new.tap { |record| record.owner = @owner }

    assert note.visible_to?(@owner)
    assert note.creatable_by?(@owner)
    assert note.editable_by?(@owner)
    refute note.destroyable_by?(@owner)
    assert note.destroyable_by?(@admin)
  end

  test 'any-of list grants if any atom passes' do
    post = Post.new(owner: @owner)

    assert post.visible_to?(@owner)   # via :owner
    assert post.visible_to?(@manager) # via :manager
    refute post.visible_to?(@stranger)
  end

  test 'admin is an atom you list, not a hidden bypass' do
    post = Post.new(owner: @owner)

    assert post.destroyable_by?(@admin)   # :admin is in the destroyable list
    refute post.editable_by?(@admin)      # but not in the editable list
  end

  test 'custom _by verb defines its predicate' do
    post = Post.new(owner: @owner)

    assert post.publishable_by?(@manager)
    refute post.publishable_by?(@owner)
  end

  test 'ruby escape hatch evaluates in the record context' do
    assert Post.new(owner: @subscriber).exportable_by?(@subscriber)
    refute Post.new(owner: @owner).exportable_by?(@owner)           # owner, no active sub
    refute Post.new(owner: @owner).exportable_by?(@subscriber)      # not the owner
  end

  test 'built-in :anyone and :nobody atoms' do
    klass = Class.new do
      include FusionPolicy::Model

      def self.name = 'Pamphlet'
      policy do
        visible_to  :anyone
        editable_by :nobody
      end
    end

    obj = klass.new
    assert obj.visible_to?(@stranger)
    refute obj.editable_by?(@admin)
  end

  test 'empty policy block is default-deny' do
    locked = Locked.new

    refute locked.visible_to?(@owner)
    refute locked.creatable_by?(@owner)
    refute locked.editable_by?(@owner)
    refute locked.destroyable_by?(@owner)
    assert Locked.respond_to?(:for_user)
  end

  test 'editing does not imply creating' do
    refute Note.new(owner: @owner).creatable_by?(@owner)
  end

  test 'keyword declarations define the predicates' do
    klass = Class.new do
      include FusionPolicy::Model

      attr_accessor :owner

      def self.name = 'Ticket'
      policy visible_to: :anyone, editable_by: %i[owner manager]
    end

    ticket = klass.new
    ticket.owner = @owner
    assert ticket.visible_to?(@stranger)
    assert ticket.editable_by?(@owner)
    assert ticket.editable_by?(@manager)
    refute ticket.editable_by?(@stranger)
    refute ticket.creatable_by?(@admin)
    refute ticket.destroyable_by?(@admin)
  end

  test 'keyword declarations and a block combine' do
    klass = Class.new do
      include FusionPolicy::Model

      def self.name = 'Draft'
      policy visible_to: :anyone, creatable_by: :manager do
        publishable_by do
          ruby { |user| user.admin? }
          reason 'Only an admin publishes.'
        end
      end
    end

    draft = klass.new
    assert draft.visible_to?(@stranger)
    assert draft.creatable_by?(@manager)
    refute draft.creatable_by?(@stranger)
    assert draft.publishable_by?(@admin)
    refute draft.publishable_by?(@manager)
  end

  test 'visible_to defines for_user and viewable_by? scopes; other models do not' do
    assert Note.respond_to?(:for_user)
    assert Post.respond_to?(:for_user)
    assert SalaryRecord.respond_to?(:for_user)
    assert Note.respond_to?(:viewable_by?)
    assert Locked.respond_to?(:viewable_by?)
  end

  test 'no policy block leaves the model vanilla' do
    refute AuditLog.fusion_policy_defined?
    refute AuditLog.respond_to?(:for_user)
    refute AuditLog.respond_to?(:viewable_by?)
    assert Note.fusion_policy_defined?
  end

  test 'owner_method is configurable' do
    original = FusionPolicy.owner_method
    FusionPolicy.owner_method = :author

    memo = Memo.new(author: @owner)
    assert memo.visible_to?(@owner)
    refute memo.visible_to?(@stranger)
  ensure
    FusionPolicy.owner_method = original
  end

  test 'owned_through derives ownership from membership in a collection on the user' do
    playlist = Playlist.new(id: 1)
    curator  = User.new(name: 'curator', playlists: [playlist])

    assert playlist.visible_to?(curator)
    assert playlist.editable_by?(curator)
    refute playlist.visible_to?(@stranger)
  end

  test 'owned_through leaves the default owner-method derivation alone elsewhere' do
    note = Note.new(owner: @owner)

    assert note.owned_by?(@owner)
    refute note.owned_by?(@stranger)
  end

  test 'with no user, every check fails except :anyone' do
    open_note = Class.new do
      include FusionPolicy::Model
      policy visible_to: :anyone
    end

    assert open_note.new.visible_to?(nil)
    refute Note.new(owner: @owner).visible_to?(nil)
    refute Post.new(owner: @owner).destroyable_by?(nil)  # :owner, :admin
    refute Post.new(owner: @owner).publishable_by?(nil)  # :manager
    refute Vault.new.visible_to?(nil)                    # a role from role_hierarchy
    refute Playlist.new(id: 1).visible_to?(nil)          # owned_through
  end

  test 'a record with no owner is owned by nobody, including no user' do
    refute Note.new(owner: nil).owned_by?(nil)
    refute Note.new(owner: nil).visible_to?(nil)
    refute Playlist.new(id: 1).owned_by?(nil)
  end

  test 'an app check declared anonymous is asked about a missing user' do
    FusionPolicy.define_check :signed_out, ruby: ->(user) { user.nil? }, sql: ->(user) { user.nil? ? all : none }, anonymous: true
    open_to_visitors = Class.new do
      include FusionPolicy::Model
      policy visible_to: :signed_out
    end

    assert open_to_visitors.new.visible_to?(nil)
    refute open_to_visitors.new.visible_to?(@owner)
  ensure
    FusionPolicy.checks.delete(:signed_out)
  end
end
