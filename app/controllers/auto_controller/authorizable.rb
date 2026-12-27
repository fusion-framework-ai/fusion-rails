class AutoController
  # Every action asks the model's policy. A model with no policy is refused, so a
  # page never shows more than a policy grants; `policy everything: :anyone` opens a
  # model to every signed-in user.
  module Authorizable
    extend ActiveSupport::Concern

    # The denial alone, not the whole of FusionPolicy::Authorizable: its after-action
    # safety net asks that every rendering action ran authorize!, and these
    # controllers check through the methods below instead.
    included do
      include FusionPolicy::AccessDeniable
    end

    # Whether a model declares a policy. One without is refused everywhere the
    # auto views read it.
    def self.policy_defined?(model)
      model.respond_to?(:fusion_policy_defined?) && model.fusion_policy_defined?
    end

    # The records of a relation the user may see: none when the model has no policy.
    def self.visible(relation, model = relation.klass, user = Current.user)
      policy_defined?(model) ? relation.merge(model.for_user(user)) : relation.none
    end

    # Whether the user may see this one record, asked of the record's own policy. A
    # record of a model with no policy is hidden, as its pages are refused.
    def self.viewable?(record, user = Current.user)
      policy_defined?(record.class) && record.visible_to?(user)
    end

    private

    # Per-record check. action: :visible | :editable | :destroyable
    def authorize_resource!(action, record = resource)
      authorize_record!(record, action)
    end

    # The record as it will be saved, so the values submitted are checked too.
    def authorize_creation!(record = model.new)
      authorize_record!(record, :creatable)
    end

    # Collection gate: 403 when the policy grants no visibility at all.
    def authorize_index!
      return if Authorizable.policy_defined?(model) && model.viewable_by?(Current.user)

      raise FusionPolicy::NotAuthorized, refusal(model.new, :index, :visible_to)
    end

    # Index collection, scoped by the policy.
    def policy_scoped(relation)
      Authorizable.visible(relation, model)
    end

    def authorize_record!(record, action)
      unless Authorizable.policy_defined?(record.class)
        raise FusionPolicy.refusal(refusal(record, action, FusionPolicy.verb_for(action)), Current.user)
      end

      result = FusionPolicy.check(Current.user, record, action)
      raise FusionPolicy.refusal(result, Current.user) unless result.authorized?
    end

    def refusal(record, action, verb)
      rule = record.class.respond_to?(:fusion_policy_rule) ? record.class.fusion_policy_rule(verb) : nil
      FusionPolicy::Result.new(authorized: false, record: record, action: action, verb: verb, rule: rule)
    end
  end
end
