# frozen_string_literal: true

require 'active_support/concern'

module FusionPolicy
  # The answer to a refused request. Include into any controller that authorizes:
  # without it, a denial escapes the action as a 500.
  module AccessDeniable
    extend ActiveSupport::Concern

    included do
      rescue_from FusionPolicy::NotAuthorized, with: :deny_access
    end

    private

    # Rendered in place, never redirected. The bounce could land on a page that also
    # denies — demote yourself and the destination refuses too — which Turbo Drive
    # turns into a loop; and a frame told to follow a redirect reports itself missing.
    def deny_access(error)
      @denial_reason = error.reason

      # JSON first: an API client reads a status and a reason, and a host with no
      # Turbo never gets asked about frames.
      if request.format == :jsonapi
        render json: { errors: [ { status: "403", title: "Forbidden", detail: @denial_reason } ], jsonapi: { version: "1.1" } },
          status: :forbidden, content_type: "application/vnd.api+json"
      elsif request.format.json?
        render json: { error: @denial_reason }, status: :forbidden
      elsif turbo_frame_request?
        @denial_frame_id = turbo_frame_request_id
        render 'auto/forbidden_frame', layout: false, status: :forbidden
      else
        render 'auto/forbidden', status: :forbidden
      end
    end
  end
end
