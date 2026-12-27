# frozen_string_literal: true

module FusionPolicy
  # Default denial message — also mirrored in config/locales/fusion_policy.en.yml.
  DEFAULT_DENIAL = "You don't have permission to do that."

  # Controller action => verb. Both controller actions (show, update, ...) and
  # bare verb stems (editable, destroyable, publishable, ...) resolve here.
  ACTION_VERBS = {
    show: :visible_to, index: :visible_to,
    new: :creatable_by, create: :creatable_by,
    edit: :editable_by, update: :editable_by,
    destroy: :destroyable_by,
    visible: :visible_to, editable: :editable_by, destroyable: :destroyable_by
  }.freeze

  # How a request for a record the user may not see is answered.
  HIDDEN_RECORDS = %i[forbidden not_found].freeze

  @checks = {}
  @owner_method = :owner
  @hidden_records = :forbidden

  class << self
    # The association/attribute the :owner atom resolves against (default :owner).
    attr_accessor :owner_method
    attr_reader :checks, :hidden_records

    # :forbidden (the default) says the user may not see the record. :not_found answers
    # as for a record that does not exist, so the answer does not say that it does.
    def hidden_records=(answer)
      unless HIDDEN_RECORDS.include?(answer)
        raise ArgumentError, "FusionPolicy.hidden_records is one of #{HIDDEN_RECORDS.map(&:inspect).join(', ')}, not #{answer.inspect}"
      end

      @hidden_records = answer
    end

    # Register an app-defined role atom. With no user, as outside a request, a check
    # fails without being asked, unless it is declared `anonymous: true`.
    def define_check(name, ruby:, sql:, anonymous: false)
      @checks[name.to_sym] = Check.new(name.to_sym, ruby: ruby, sql: sql, anonymous: anonymous)
    end

    def check_for(name)
      @checks.fetch(name.to_sym) do
        raise Error, "Unknown policy check #{name.inspect}; register it with FusionPolicy.define_check"
      end
    end

    def verb_for(action)
      sym = action.to_sym
      return ACTION_VERBS[sym] if ACTION_VERBS.key?(sym)

      str = sym.to_s
      return sym if str.end_with?('_by', '_to')

      :"#{str}_by"
    end

    # Per-record check used by the controller concern. Returns a Result.
    def check(user, record, action)
      verb = verb_for(action)
      predicate = :"#{verb}?"
      raise PolicyNotDefined, "#{record.class} has no policy rule for #{predicate}" unless record.respond_to?(predicate)

      authorized = record.public_send(predicate, user)
      rule = record.class.respond_to?(:fusion_policy_rule) ? record.class.fusion_policy_rule(verb) : nil
      Result.new(authorized: authorized, record: record, action: action, verb: verb, rule: rule)
    end

    # The error a refused check raises. Only a saved record can be hidden: an index
    # and a new record name none, so refusing them gives nothing away. The error for a
    # hidden one reads as Rails' own does for an id from the request, which is a string.
    def refusal(result, user)
      record = saved_record(result.record) if hidden_records == :not_found
      return NotAuthorized.new(result) if record.nil? || visible?(record, user)

      model = record.class.respond_to?(:base_class) ? record.class.base_class : record.class
      key = model.respond_to?(:primary_key) ? model.primary_key : 'id'
      id = record.id.to_s
      ActiveRecord::RecordNotFound.new("Couldn't find #{model.name} with '#{key}'=#{id.inspect}", model.name, key, id)
    end

    # The record as the database holds it. A refused update holds the values submitted,
    # which must not decide whether the user may see the record.
    def saved_record(record)
      return unless record.respond_to?(:persisted?) && record.persisted?

      record = record.to_model if record.respond_to?(:to_model)
      record.class.respond_to?(:unscoped) ? record.class.unscoped.find(record.id_in_database) : record
    end

    def visible?(record, user)
      record.respond_to?(:visible_to?) && record.visible_to?(user)
    end
    private :saved_record, :visible?

    # Ruby side of a rule: any-of over the atoms, or the escape-hatch lambda.
    def evaluate_rule(record, rule, user)
      return false if rule.nil?

      if rule.escape_hatch?
        !!record.instance_exec(user, &rule.ruby)
      else
        rule.atoms.any? do |atom|
          check = check_for(atom)
          (user || check.anonymous?) && record.instance_exec(user, &check.ruby)
        end
      end
    end

    # SQL side of a visible_to rule: union the atoms' relations with .or, or the
    # escape-hatch sql lambda. Returns a chainable relation (never materialised).
    def scope_for(klass, rule, user)
      return klass.none if rule.nil?

      if rule.escape_hatch?
        klass.instance_exec(user, &rule.sql)
      else
        rule.atoms.reduce(klass.none) do |relation, atom|
          check = check_for(atom)
          user || check.anonymous? ? relation.or(klass.instance_exec(user, &check.sql)) : relation
        end
      end
    end
  end

  # Built-in atoms — always available. Admin is an atom you list, NOT a hidden
  # bypass: it only grants access where you write it.
  define_check :anyone, ruby: ->(_user) { true }, sql: ->(_user) { all }, anonymous: true
  define_check :nobody, ruby: ->(_user) { false }, sql: ->(_user) { none }
  define_check :admin, ruby: lambda(&:admin?), sql: ->(user) { user.admin? ? all : none }

  # :owner reads one contract — owned_by?(user) and the owned_by(user) scope — so
  # every model answers ownership the same way however it derives it. The default
  # derivation compares the record's owner method (FusionPolicy.owner_method) to
  # the user; `owned_through` in a policy block replaces it with membership in a
  # collection on the user.
  define_check :owner,
               ruby: ->(user) { owned_by?(user) },
               sql: ->(user) { owned_by(user) }
end
