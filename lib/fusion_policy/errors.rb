# frozen_string_literal: true

module FusionPolicy
  class Error < StandardError; end

  # Raised by FusionPolicy.check when a record has no predicate for the action.
  class PolicyNotDefined < Error; end

  # Raised by the controller's verify_fusion_authorization (development only).
  class MissingAuthorization < Error; end

  # Raised by authorize! when the check fails. Carries the Result so the
  # rescue_from handler can read result.reason.
  class NotAuthorized < Error
    attr_reader :result

    def initialize(result)
      @result = result
      super(result.respond_to?(:reason) ? result.reason : 'Not authorized')
    end

    def reason
      result.respond_to?(:reason) ? result.reason : message
    end
  end
end
