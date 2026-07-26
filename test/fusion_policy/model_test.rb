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
    refute locked.editable_by?(@owner)
    refute locked.destroyable_by?(@owner)
    assert Locked.respond_to?(:for_user)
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
end
