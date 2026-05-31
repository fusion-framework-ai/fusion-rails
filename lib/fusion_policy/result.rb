# frozen_string_literal: true

require 'i18n'
require 'active_support/core_ext/string/inflections'

module FusionPolicy
  # The outcome of a per-record check. Carries everything needed to resolve a
  # human denial reason via i18n, most-specific-first.
  class Result
    attr_reader :record, :action, :verb, :rule

    def initialize(authorized:, record:, action:, verb:, rule:)
      @authorized = authorized
      @record     = record
      @action     = action
      @verb       = verb
      @rule       = rule
    end

    def authorized? = @authorized

    def reason
      return rule.reason_text if rule&.reason_text

      I18n.t(reason_keys.first, default: reason_keys.drop(1) + [DEFAULT_DENIAL])
    end

    private

    # 1) <model>.<action>  2) <action>  3) <check> (single atom only)  4) default
    def reason_keys
      keys = []
      keys << :"fusion_policy.denied.#{model_key}.#{action}"
      keys << :"fusion_policy.denied.#{action}"
      keys << :"fusion_policy.denied.#{single_atom}" if single_atom
      keys << :'fusion_policy.denied.default'
      keys
    end

    # A per-check key is only meaningful when exactly one atom was involved;
    # for any-of rules no single atom is "the" reason, so it is skipped.
    def single_atom
      return nil if rule.nil? || rule.escape_hatch?

      rule.atoms.size == 1 ? rule.atoms.first : nil
    end

    def model_key
      klass = record.class
      if klass.respond_to?(:model_name)
        klass.model_name.i18n_key
      else
        klass.name.underscore.to_sym
      end
    end
  end
end
