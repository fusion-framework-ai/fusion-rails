class AutoController
  # Soft integration with fusion-policy. Only active when fusion-policy is loaded
  # AND the controller's model declares a `policy do ... end` block. Otherwise the
  # auto-controller behaves exactly as before (gated only by `authenticated?`).
  module Authorizable
    extend ActiveSupport::Concern

    included do
      if defined?(FusionPolicy)
        rescue_from FusionPolicy::NotAuthorized, with: :deny_access
      end
    end

    private

    # Render a Forbidden response in place — never redirect. Redirecting could
    # bounce to a page that also denies (e.g. after demoting yourself) and make
    # Turbo Drive loop, or break a Turbo Frame request ("frame missing").
    def deny_access(error)
      @denial_reason = error.reason
      if turbo_frame_request?
        @denial_frame_id = turbo_frame_request_id
        render "auto/forbidden_frame", layout: false, status: :forbidden
      else
        render "auto/forbidden", status: :forbidden
      end
    end

    def policy_enforced?
      defined?(FusionPolicy) &&
        model.respond_to?(:fusion_policy_defined?) &&
        model.fusion_policy_defined?
    end

    # Per-record check on the loaded resource. action: :visible | :editable | :destroyable
    def authorize_resource!(action)
      return unless policy_enforced?

      result = FusionPolicy.check(Current.user, resource, action)
      raise FusionPolicy::NotAuthorized, result unless result.authorized?
    end

    # new/create. Uses creatable_by? when the model declares it, else editable_by?.
    def authorize_creation!
      return unless policy_enforced?

      probe  = model.new
      action = probe.respond_to?(:creatable_by?) ? :creatable : :editable
      result = FusionPolicy.check(Current.user, probe, action)
      raise FusionPolicy::NotAuthorized, result unless result.authorized?
    end

    # Collection gate: 403 when the policy grants no visibility at all.
    def authorize_index!
      return unless policy_enforced?
      return if model.viewable_by?(Current.user)

      rule = model.fusion_policy_rule(:visible_to)
      raise FusionPolicy::NotAuthorized,
            FusionPolicy::Result.new(authorized: false, record: model.new,
                                     action: :index, verb: :visible_to, rule: rule)
    end

    # Index collection, scoped by the policy when enforced.
    def policy_scoped(relation)
      policy_enforced? ? relation.merge(model.for_user(Current.user)) : relation
    end
  end
end
