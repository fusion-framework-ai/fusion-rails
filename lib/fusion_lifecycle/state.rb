# frozen_string_literal: true

module FusionLifecycle
  # One state of a lifecycle. A model is in it when its record exists or its condition
  # holds; the first state, which has neither, is where every record starts.
  State = Data.define(:name, :record, :condition, :scope, :from, :color) do
    def holds_for?(owner)
      if record
        # An unsaved record is a state not yet entered.
        owner.public_send(record)&.persisted? || false
      elsif condition.is_a?(Proc)
        owner.instance_exec(&condition)
      elsif condition
        owner.send(condition)
      else
        true
      end
    end
  end
end
