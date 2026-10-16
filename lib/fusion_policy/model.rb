# frozen_string_literal: true

require 'active_support/concern'

module FusionPolicy
  # Included into ActiveRecord::Base (via the Railtie). Provides the `policy`
  # class macro. A model with no `policy` block stays vanilla Active Record —
  # `for_user` is not defined and nothing is intercepted.
  module Model
    extend ActiveSupport::Concern

    STANDARD_VERBS = %i[visible_to creatable_by editable_by destroyable_by].freeze

    # Who a guarded field is read for: the viewer set with viewed_by, else the
    # signed-in person (Current.user), else nobody — and with nobody the field reads
    # as it is. So every read in a request is guarded without anyone saying so, and
    # a job, the console or a fixture, where there is no Current.user, still works;
    # code that renders for a person outside a request names the viewer itself.
    attr_accessor :fusion_policy_viewer

    def fusion_policy_effective_viewer
      fusion_policy_viewer || (Current.user if defined?(Current) && Current.respond_to?(:user))
    end

    # A validation judges the record's data, not what the viewer may see of it: a
    # person who may not read a required field can still save the record.
    def run_validations!
      @_fusion_policy_unguarded = true
      super
    ensure
      @_fusion_policy_unguarded = false
    end

    def viewed_by(user)
      # Every association is declared by now, so a rule on a key or an association
      # can reach its other half.
      self.class.fusion_policy_install_field_readers
      self.fusion_policy_viewer = user
      self
    end

    # The set of roles this record's role grants (itself + everything it inherits),
    # per the class's `role_hierarchy` declaration. Only meaningful where declared.
    def effective_roles
      attribute = self.class.fusion_role_attribute
      return [] if attribute.nil?

      own = public_send(attribute)&.to_sym
      return [] if own.nil?

      self.class.fusion_role_closures.fetch(own, [own])
    end

    def has_role?(name) # rubocop:disable Naming/PredicatePrefix
      effective_roles.include?(name.to_sym)
    end

    # The :owner atom's contract, default derivation: the record's owner method
    # (FusionPolicy.owner_method) compared to the user. A policy block's
    # `owned_through` replaces this (and the owned_by scope) with membership in a
    # collection on the user.
    def owned_by?(user)
      !user.nil? && public_send(FusionPolicy.owner_method) == user
    end

    class_methods do
      def policy(**declarations, &block)
        dsl = FusionPolicy::DSL.new
        # everything: first, so a verb named beside it replaces its share wherever it is written.
        declarations.sort_by { |verb, _| verb == :everything ? 0 : 1 }.each { |verb, atoms| dsl.public_send(verb, *Array(atoms)) }
        dsl.instance_eval(&block) if block

        @_fusion_policy_rules = dsl.rules
        @_fusion_policy_field_rules = dsl.field_rules
        @_fusion_policy_defined = true

        _fusion_define_ownership(dsl.owned_through_association) if dsl.owned_through_association
        dsl.rules.each { |verb, rule| _fusion_define_predicate(verb, rule) }
        # Default-deny: any standard verb left undeclared answers false.
        (STANDARD_VERBS - dsl.rules.keys).each { |verb| _fusion_define_predicate(verb, nil) }
        _fusion_define_for_user(dsl.rules[:visible_to])
        fusion_policy_install_field_readers
      end

      # The default owner-method scope, overridden by `owned_through`.
      def owned_by(user)
        user.nil? ? none : where(FusionPolicy.owner_method => user)
      end

      # A subclass answers with the policy it inherits, as field rules do.
      def fusion_policy_defined?
        @_fusion_policy_defined == true ||
          (superclass.respond_to?(:fusion_policy_defined?) && superclass.fusion_policy_defined?)
      end

      def fusion_policy_field_rules
        @_fusion_policy_field_rules ||
          (superclass.respond_to?(:fusion_policy_field_rules) ? superclass.fusion_policy_field_rules : {})
      end

      # A rule on a belongs_to's foreign key covers the association it backs, and a
      # rule on the association covers its key: they are one fact about the record,
      # read by either name. Readers are installed for what the class knows at policy
      # time and topped up at the first viewed_by, by which point every association
      # is declared. A subclass installs on the class that declared the policy.
      def fusion_policy_install_field_readers
        declaring = self
        until declaring.instance_variable_defined?(:@_fusion_policy_field_rules) || !declaring.superclass.respond_to?(:fusion_policy_field_rules)
          declaring = declaring.superclass
        end
        declaring._fusion_install_field_readers
      end

      def _fusion_install_field_readers
        installed = (@_fusion_policy_installed_readers ||= [])
        pending = _fusion_expanded_field_rules.reject { |name, _rule| installed.include?(name) }
        return if pending.empty?

        installed.concat(pending.keys)
        _fusion_define_field_readers(pending)
      end

      def _fusion_expanded_field_rules
        rules = fusion_policy_field_rules.dup
        return rules unless respond_to?(:reflect_on_all_associations)

        reflect_on_all_associations(:belongs_to).each do |reflection|
          key, name = reflection.foreign_key.to_sym, reflection.name.to_sym
          rules[name] = rules[key] if rules.key?(key) && !rules.key?(name)
          rules[key] = rules[name] if rules.key?(name) && !rules.key?(key)
        end
        rules
      end
      def fusion_policy_rule(verb)
        return @_fusion_policy_rules[verb.to_sym] if @_fusion_policy_rules

        superclass.fusion_policy_rule(verb) if superclass.respond_to?(:fusion_policy_rule)
      end

      # Declare an inheritance graph over the model's role attribute and register a
      # fusion-policy atom per role that honours it. Higher roles satisfy lower ones:
      #
      #   role_hierarchy admin: %i[member], member: %i[readonly], finance: %i[member]
      #
      # gives admin ⊇ member ⊇ readonly and finance ⊇ member. Each declared role
      # becomes an atom usable in a policy (`visible_to :member` also admits an admin).
      # The role value is read from `role:` (default :role).
      def role_hierarchy(role: :role, **inheritance)
        inheritance = inheritance.to_h do |name, parents|
          [name.to_sym, Array(parents).map(&:to_sym)]
        end
        names = (inheritance.keys + inheritance.values.flatten).uniq

        closure = lambda do |name, seen = []|
          return [] if seen.include?(name)

          ([name] + (inheritance[name] || []).flat_map { |p| closure.call(p, seen + [name]) }).uniq
        end

        @_fusion_role_attribute = role
        @_fusion_role_closures = names.to_h { |name| [name, closure.call(name)] }.freeze

        names.each do |name|
          FusionPolicy.define_check name,
                                    ruby: ->(user) { user.has_role?(name) },
                                    sql: ->(user) { user.has_role?(name) ? all : none }
        end
      end

      def fusion_role_attribute = @_fusion_role_attribute
      def fusion_role_closures = @_fusion_role_closures || {}

      private

      # `owned_through :sessions` — both halves of the :owner contract derive from
      # the one user-side association, so the scope and the predicate cannot
      # drift. The predicate asks the database (exists?) like the scope does —
      # membership is an id question, and in-memory traversal of a through-chain
      # breaks on unpersisted records (a new-record editable_by? check). Plain
      # collections (no exists?) answer in memory.
      def _fusion_define_ownership(association)
        define_singleton_method(:owned_by) do |user|
          user.nil? ? none : where(id: user.public_send(association))
        end
        define_method(:owned_by?) do |user|
          return false if user.nil?

          collection = user.public_send(association)
          collection.respond_to?(:exists?) ? collection.exists?(id) : collection.include?(self)
        end
      end

      def _fusion_define_predicate(verb, rule)
        define_method(:"#{verb}?") do |user|
          FusionPolicy.evaluate_rule(self, rule, user)
        end
      end

      def _fusion_define_for_user(rule)
        define_singleton_method(:for_user) do |user|
          FusionPolicy.scope_for(self, rule, user)
        end

        # Collection-access gate: true when the policy could grant this user any
        # visibility at all. Role atoms compile to all/none and owner to where(...),
        # so a structurally-empty (null) for_user means "no access", while a real
        # relation means "access" (even if it currently matches no rows).
        define_singleton_method(:viewable_by?) do |user|
          !for_user(user).null_relation?
        end
      end

      def _fusion_define_field_readers(field_rules)
        return if field_rules.empty?

        mod = Module.new
        field_rules.each do |name, rule|
          mod.define_method(name) do
            value = super()
            viewer = @_fusion_policy_unguarded ? nil : fusion_policy_effective_viewer
            if viewer && !FusionPolicy.evaluate_rule(self, rule, viewer)
              FusionPolicy::ForbiddenField.new
            else
              value
            end
          end
        end
        prepend mod
      end
    end
  end
end
