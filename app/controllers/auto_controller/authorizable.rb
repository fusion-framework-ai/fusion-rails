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
    # The policy's records are matched by primary key, so they narrow the relation
    # whatever columns the policy filters by. Merged instead, a condition of the
    # policy's replaces the relation's own condition on the same column, such as the
    # parent of a nested index, and records of another parent are listed.
    def self.visible(relation, model = relation.klass, user = Current.user)
      return relation.none unless policy_defined?(model)

      permitted = permitted_records(model, user)
      return relation.none if permitted.null_relation?
      return relation if unconditional?(permitted)

      if model.primary_key.is_a?(String)
        relation.where(model.primary_key => permitted.select(model.arel_table[model.primary_key]))
      else
        # No single column names a record of a view, or of a composite key, so the two
        # sets of conditions are both asked. `and` raises on a policy that holds more
        # than conditions, such as a join.
        relation.and(relation.unscope(:where).merge(permitted))
      end
    end

    # The records of a parent's collection the user may see, which its tab lists.
    def self.visible_children(parent, association, user = Current.user)
      visible(parent.public_send(association.name), association.klass, user)
    end

    # How many those are, which its tab counts. A counter cache on the parent holds
    # them all, so it answers only for a user who may see them all.
    def self.visible_children_count(parent, association, user = Current.user)
      counter = "#{association.name}_count"
      return parent.public_send(counter) if parent.class.column_names.include?(counter) && sees_all?(association.klass, user)

      # An association that groups counts each group: one for each of its rows.
      size = visible_children(parent, association, user).size
      size.is_a?(Hash) ? size.size : size
    end

    def self.sees_all?(model, user)
      return false unless policy_defined?(model)

      permitted = permitted_records(model, user)
      !permitted.null_relation? && unconditional?(permitted)
    end
    private_class_method :sees_all?

    # The records the policy shows the user, as a set: its order and its columns say
    # nothing of which records those are, and PostgreSQL refuses a subquery that orders
    # distinct ids by another column. With a limit, the order chooses the records. The
    # ids of another model's records would match this one's by chance, so they are refused.
    def self.permitted_records(model, user)
      permitted = model.for_user(user)
      unless permitted.klass.table_name == model.table_name
        raise FusionPolicy::Error, "The policy of #{model.name} returns records of #{permitted.klass.name} from its sql: it must return records of #{model.name}"
      end

      permitted = permitted.except(:order, :reordering) unless permitted.limit_value || permitted.offset_value
      permitted.except(:select)
    end
    private_class_method :permitted_records

    # The whole model, as for :anyone, or for an admin under `:owner, :admin`, whose
    # condition is there and empty: a policy with nothing to narrow by.
    def self.unconditional?(permitted) = permitted.values.values.all?(&:blank?)
    private_class_method :unconditional?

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
        raise FusionPolicy::NotAuthorized, refusal(record, action, FusionPolicy.verb_for(action))
      end

      result = FusionPolicy.check(Current.user, record, action)
      raise FusionPolicy::NotAuthorized, result unless result.authorized?
    end

    def refusal(record, action, verb)
      rule = record.class.respond_to?(:fusion_policy_rule) ? record.class.fusion_policy_rule(verb) : nil
      FusionPolicy::Result.new(authorized: false, record: record, action: action, verb: verb, rule: rule)
    end
  end
end
