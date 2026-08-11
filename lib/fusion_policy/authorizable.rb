# frozen_string_literal: true

require 'active_support/concern'
require 'fusion_policy/access_deniable'

module FusionPolicy
  # Include into a controller that should authorize: it gains the asking
  # (authorize!, authorized_scope) and, through AccessDeniable, the answer when the
  # policy says no. This is the ONLY place in the gem that reads Current.user —
  # model-layer for_user and the predicates are pure functions of their explicit
  # user argument.
  module Authorizable
    extend ActiveSupport::Concern
    include AccessDeniable

    included do
      after_action :verify_fusion_authorization
    end

    # Collection scoping; fills in Current.user as a convenience.
    def authorized_scope(relation)
      @_fusion_authorized = true
      relation.for_user(Current.user)
    end

    # Per-record check. user: defaults to Current.user but is overridable.
    def authorize!(record, action: action_name, user: Current.user)
      @_fusion_authorized = true
      result = FusionPolicy.check(user, record, action)
      raise FusionPolicy::NotAuthorized, result unless result.authorized?

      result
    end

    private

    # Safety net for the common mistake: a rendered response without any check.
    # Raises in development, logs in production. Skips redirects and head.
    def verify_fusion_authorization
      return if @_fusion_authorized
      return unless fusion_response_rendered?

      message = "#{self.class}##{action_name} rendered without authorizing " \
                '(call authorize! or authorized_scope)'

      raise FusionPolicy::MissingAuthorization, message unless fusion_production?

      fusion_logger&.warn("[FusionPolicy] #{message}")
    end

    def fusion_response_rendered?
      return false if response.nil?

      status = response.status
      return false if status.nil? || (300..399).cover?(status)

      body = response.body
      !(body.nil? || body.empty?)
    end

    def fusion_production?
      defined?(Rails) && Rails.respond_to?(:env) && Rails.env.production?
    end

    def fusion_logger
      Rails.logger if defined?(Rails) && Rails.respond_to?(:logger)
    end
  end
end
