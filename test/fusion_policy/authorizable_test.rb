# frozen_string_literal: true

require 'test_helper'

# Stand-in for the app's Current (the one place the gem reads a user from).
class Current
  class << self
    attr_accessor :user
  end
end

class FakeResponse
  attr_accessor :status, :body

  def initialize(status: 200, body: 'rendered')
    @status = status
    @body = body
  end
end

class StubController
  # satisfy the `included do` hooks — the concern's own, and AccessDeniable's
  def self.after_action(*); end

  class << self
    attr_reader :rescued

    def rescue_from(error, with:)
      @rescued = { error: error, with: with }
    end
  end

  include FusionPolicy::Authorizable

  attr_accessor :action_name, :response

  def initialize(action_name: 'show', response: FakeResponse.new)
    @action_name = action_name
    @response = response
  end
end

class AuthorizableTest < ActiveSupport::TestCase
  setup do
    @owner    = User.new(name: 'owner')
    @stranger = User.new(name: 'stranger')
    Current.user = @owner
  end

  teardown { Current.user = nil }

  # The point of the roll-in: a controller that can ask can also answer. Including
  # the verb without the denial left every refusal escaping as a 500.
  test 'the denial comes with the verb' do
    assert_equal FusionPolicy::NotAuthorized, StubController.rescued[:error]
    assert_equal :deny_access, StubController.rescued[:with]
    assert_includes StubController.private_instance_methods, :deny_access
  end

  test 'authorize! returns the result when permitted' do
    ctrl = StubController.new(action_name: 'show')

    assert ctrl.authorize!(Post.new(owner: @owner)).authorized?
  end

  test 'authorize! raises NotAuthorized carrying a reason when denied' do
    Current.user = @stranger
    ctrl = StubController.new(action_name: 'show')

    error = assert_raises(FusionPolicy::NotAuthorized) { ctrl.authorize!(Post.new(owner: @owner)) }
    assert_equal FusionPolicy::DEFAULT_DENIAL, error.reason
  end

  test 'authorize! maps an explicit action to its verb' do
    post = Post.new(owner: @owner)
    assert StubController.new.authorize!(post, action: :editable).authorized?

    Current.user = @stranger
    assert_raises(FusionPolicy::NotAuthorized) { StubController.new.authorize!(post, action: :editable) }
  end

  test 'authorize! surfaces an escape-hatch inline reason' do
    error = assert_raises(FusionPolicy::NotAuthorized) do
      StubController.new.authorize!(Post.new(owner: @owner), action: :exportable)
    end

    assert_equal 'You need an active subscription to export.', error.reason
  end

  test 'authorized_scope delegates to for_user(Current.user)' do
    captured = nil
    relation = Object.new
    relation.define_singleton_method(:for_user) do |user|
      captured = user
      [:scoped, user]
    end

    assert_equal [:scoped, @owner], StubController.new.authorized_scope(relation)
    assert_equal @owner, captured
  end

  test 'verify passes once a check has run' do
    ctrl = StubController.new
    ctrl.authorize!(Post.new(owner: @owner))

    assert_nil ctrl.send(:verify_fusion_authorization)
  end

  test 'verify raises when a body was rendered without authorizing' do
    ctrl = StubController.new(response: FakeResponse.new(status: 200, body: '<html>'))

    assert_raises(FusionPolicy::MissingAuthorization) { ctrl.send(:verify_fusion_authorization) }
  end

  test 'verify skips redirects' do
    ctrl = StubController.new(response: FakeResponse.new(status: 302, body: ''))

    assert_nil ctrl.send(:verify_fusion_authorization)
  end

  test 'verify skips empty (head) responses' do
    ctrl = StubController.new(response: FakeResponse.new(status: 204, body: ''))

    assert_nil ctrl.send(:verify_fusion_authorization)
  end
end
