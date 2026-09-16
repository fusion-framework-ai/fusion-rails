# frozen_string_literal: true

require 'test_helper'

# Stands in for a controller: records the rescue registered when the concern is
# included, and the render the denial performs.
class DeniableController
  class << self
    attr_reader :rescued

    def rescue_from(error, with:)
      @rescued = { error: error, with: with }
    end
  end

  include FusionPolicy::AccessDeniable

  attr_reader :rendered
  attr_writer :inside_a_frame, :asking_for_json

  def turbo_frame_request? = @inside_a_frame
  def turbo_frame_request_id = 'invitations'

  # All the denial asks of the request is whether it wants JSON.
  def request = Struct.new(:format).new(Struct.new(:json?).new(@asking_for_json))

  def render(template = nil, **options)
    @rendered = options.merge(template: template)
  end

  # A reason is all the denial reads off the result, so that is all this supplies.
  def deny(reason)
    send :deny_access, FusionPolicy::NotAuthorized.new(Struct.new(:reason).new(reason))
  end

  def denial_reason = instance_variable_get(:@denial_reason)
  def denial_frame_id = instance_variable_get(:@denial_frame_id)
end

class AccessDeniableTest < ActiveSupport::TestCase
  setup { @controller = DeniableController.new }

  test 'including it is what makes a denial an answer rather than a 500' do
    assert_equal FusionPolicy::NotAuthorized, DeniableController.rescued[:error]
    assert_equal :deny_access, DeniableController.rescued[:with]
  end

  test 'a refused page renders the forbidden page, carrying the reason' do
    @controller.deny 'Only an admin may do that.'

    assert_equal 'auto/forbidden', @controller.rendered[:template]
    assert_equal :forbidden, @controller.rendered[:status]
    assert_equal 'Only an admin may do that.', @controller.denial_reason
  end

  test 'a refused frame answers inside the frame that asked' do
    @controller.inside_a_frame = true

    @controller.deny 'Only an admin may do that.'

    assert_equal 'auto/forbidden_frame', @controller.rendered[:template]
    assert_equal :forbidden, @controller.rendered[:status]
    assert_equal false, @controller.rendered[:layout]
    assert_equal 'invitations', @controller.denial_frame_id
  end

  test 'a refused JSON request gets the status and the reason, and no page' do
    @controller.asking_for_json = true
    @controller.inside_a_frame = true

    @controller.deny 'Only an admin may do that.'

    assert_nil @controller.rendered[:template]
    assert_equal({ error: 'Only an admin may do that.' }, @controller.rendered[:json])
    assert_equal :forbidden, @controller.rendered[:status]
  end

  test 'deny_access stays private, so it is never routable' do
    assert_not_includes DeniableController.public_instance_methods, :deny_access
  end
end
