# frozen_string_literal: true

require "active_support/core_ext/array/conversions"
require "active_support/core_ext/array/wrap"
require "active_support/core_ext/string/inflections"

module FusionLifecycle
  # The lifecycle a model declares: its states, in order. A record is in the last
  # state that holds for it.
  class Definition
    attr_reader :model, :attribute, :states

    def initialize(model, attribute, &block)
      @model = model
      @attribute = attribute.to_sym
      @states = []
      instance_eval(&block)
      raise ArgumentError, "#{model.name}: lifecycle declares no state" if states.empty?

      states.freeze
    end

    def state(name, record: nil, if: nil, scope: nil, from: nil, color: nil)
      condition = binding.local_variable_get(:if)
      name = name.to_s
      problem = problem_with(name, record, condition, scope, from)
      raise ArgumentError, "#{model.name}: lifecycle state :#{name} #{problem}" if problem

      states << State.new(name:, record:, condition:, scope:, from: from && Array.wrap(from).map(&:to_s), color:)
    end

    def [](name) = states.find { |state| state.name == name.to_s }

    # The has_one associations the states are read from, for a page that shows many
    # records to preload.
    def records = states.filter_map(&:record)

    def status_of(owner) = states.reverse_each.find { |state| state.holds_for?(owner) }.name

    # The records of a relation that are in a state: those it holds for, less those a
    # later state holds for.
    def in_state(relation, state)
      key = model.primary_key
      held = states.first == state ? relation : relation.where(key => keys_held(state))
      states.drop(states.index(state) + 1).reduce(held) { |records, later| records.where.not(key => keys_held(later)) }
    end

    # Adds an error to a new state record whose parent is in none of the states it follows.
    def validate_entry(state_record, state)
      if (owner = owner_of(state_record, state))
        status = status_of(owner)
        refuse(state_record, state, status) unless state.from.include?(status)
      end
    end

    # A new state record for a parent, outside the parent's association.
    def detached_record(owner, state, ...)
      reflection = model.reflect_on_association(state.record)
      reflection.klass.new(...).tap { |state_record| state_record[reflection.foreign_key] = owner.id }
    end

    private
      def problem_with(name, record, condition, scope, from)
        if self[name]
          "is declared twice"
        elsif states.empty?
          "is the first, where every record starts, so it takes only color:" if record || condition || scope || from
        elsif record && (condition || scope)
          "takes record:, or if: and scope:, not both"
        elsif !record && !(condition && scope)
          "needs record:, or if: for one record and scope: for many"
        elsif !record && from
          "takes from: only with record:, because from: guards the creation of that record"
        elsif record && !own_has_one?(record)
          "needs has_one :#{record}, declared above lifecycle, without through: or as:"
        elsif (unknown = Array.wrap(from).find { |earlier| !self[earlier] })
          # A parent in a state above this one has no record for this state, so the
          # guard refuses a second one too.
          "names from: :#{unknown}, which is not a state listed above it"
        end
      end

      def own_has_one?(record)
        reflection = model.reflect_on_association(record)
        reflection&.macro == :has_one && !reflection.through_reflection? && !reflection.options[:as]
      end

      # The keys of the records a state holds for, as a subquery. A join on the relation
      # would turn a preload of the same records into one joined query.
      def keys_held(state)
        if state.record
          reflection = model.reflect_on_association(state.record)
          state_records = reflection.klass.where.not(reflection.foreign_key => nil)
          state_records = state_records.instance_exec(&reflection.scope) if reflection.scope
          state_records.select(reflection.foreign_key)
        else
          model.unscoped.instance_exec(&state.scope).select(model.arel_table[model.primary_key])
        end
      end

      # Read again, because a new state record assigned its parent hides one already
      # saved, and under a lock, so two requests cannot both enter a state from one.
      def owner_of(state_record, state)
        reflection = model.reflect_on_association(state.record)
        key = state_record[reflection.foreign_key]
        if key
          model.lock.find_by(model.primary_key => key)
        elsif reflection.inverse_of
          state_record.public_send(reflection.inverse_of.name)
        end
      end

      def refuse(state_record, state, status)
        state_record.errors.add :base, :refused_by_lifecycle, record: model.model_name.human, status: words(status), state: words(state.name),
          from: state.from.map { |name| words(name) }.to_sentence(two_words_connector: " or ", last_word_connector: " or ")
      end

      def words(name) = name.humanize(capitalize: false)
  end
end
