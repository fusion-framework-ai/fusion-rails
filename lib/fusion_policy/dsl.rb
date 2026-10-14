# frozen_string_literal: true

module FusionPolicy
  # A single declaration inside a policy block, e.g. `editable_by :finance, :owner`
  # or an escape-hatch `exportable_by do ruby {} sql {} reason "" end`.
  class Rule
    attr_accessor :verb, :atoms, :ruby, :sql, :reason_text

    def initialize(verb)
      @verb = verb
      @atoms = []
    end

    def escape_hatch? = !ruby.nil? || !sql.nil?
  end

  # Collects `ruby {}`, `sql {}`, `reason ""` for an off-vocabulary rule.
  class EscapeHatch
    def ruby(&block)
      block ? @ruby = block : @ruby
    end

    def sql(&block)
      block ? @sql = block : @sql
    end

    def reason(text = nil)
      text ? @reason_text = text : @reason_text
    end

    attr_reader :reason_text
  end

  # Collects the verbs inside a `field <name> do ... end` block (visible_to only).
  class FieldDSL
    attr_reader :rule

    def initialize
      @rule = Rule.new(:visible_to)
    end

    def visible_to(*atoms)
      @rule.atoms = atoms.map(&:to_sym)
    end
  end

  # Evaluates a `policy do ... end` block ONCE, at class-definition time, and
  # records the declared rules. method_missing lives only here and fires only
  # while parsing the block — never on any per-request path.
  class DSL
    attr_reader :rules, :field_rules, :owned_through_association

    def initialize
      @rules = {}
      @field_rules = {}
    end

    # `owned_through :assigned_invoices` — "mine" is membership in a
    # collection on the user ("the user's assigned_invoices include this
    # record"). The policy macro turns this into the model's owned_by scope and
    # owned_by?(user) predicate — the contract the built-in :owner atom reads —
    # replacing the default owner-method comparison. The user side of the
    # traversal lives where it belongs: in the user class's association.
    def owned_through(user_association)
      @owned_through_association = user_association.to_sym
    end

    # `everything :member` — the four standard verbs at once. A verb declared after
    # it replaces its share: `everything :member` then `destroyable_by :admin`.
    def everything(*atoms)
      Model::STANDARD_VERBS.each { |verb| @rules[verb] = build_rule(verb, atoms, nil) }
    end

    def field(name, &block)
      collector = FieldDSL.new
      collector.instance_eval(&block) if block
      @field_rules[name.to_sym] = collector.rule
    end

    def respond_to_missing?(_name, _include_private = false) = true

    def method_missing(verb, *atoms, &block)
      @rules[verb] = build_rule(verb, atoms, block)
    end

    private

    def build_rule(verb, atoms, block)
      rule = Rule.new(verb)
      if block
        hatch = EscapeHatch.new
        hatch.instance_eval(&block)
        rule.ruby = hatch.ruby
        rule.sql = hatch.sql
        rule.reason_text = hatch.reason_text
      else
        rule.atoms = atoms.map(&:to_sym)
      end
      rule
    end
  end
end
