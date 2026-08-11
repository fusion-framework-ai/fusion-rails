class AutoController
  # Soft integration with fusion-policy. Only active when fusion-policy is loaded
  # AND the controller's model declares a `policy do ... end` block. Otherwise the
  # auto-controller behaves exactly as before (gated only by `authenticated?`).
  module Authorizable
    extend ActiveSupport::Concern

    # The denial alone, not the whole of FusionPolicy::Authorizable: its after-action
    # safety net asks that every rendering action ran a check, and these controllers
    # check without going through authorize! — and for a model with no policy block
    # they check nothing at all, which is the soft integration working as intended.
    included do
      include FusionPolicy::AccessDeniable if defined?(FusionPolicy)
    end

    private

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

      probe = model.new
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
