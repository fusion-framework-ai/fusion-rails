# frozen_string_literal: true

require "active_support/concern"

module FusionLifecycle
  # Included into ActiveRecord::Base by the railtie. Gives every model `lifecycle`,
  # and a model that declares one its status, a scope for each state, a color for
  # each badge, and a guard on each state record.
  module Model
    extend ActiveSupport::Concern

    included do
      class_attribute :_lifecycle, instance_accessor: false
    end

    # A method of the model's own wins over these, and reaches them with super.
    module Colors
      def status_color(status)
        lifecycle[status]&.color || (defined?(super) ? super : :info)
      end
    end

    class_methods do
      def lifecycle(attribute = :status, &block)
        return _lifecycle unless block
        raise ArgumentError, "#{name}: lifecycle is already declared" if _lifecycle

        definition = self._lifecycle = Definition.new(self, attribute, &block)
        include lifecycle_methods(definition)
        extend Colors
        definition.states.each do |state|
          define_lifecycle_scope(definition, state)
          guard_lifecycle_record(definition, state) if state.from
        end
        definition
      end

      private
        def lifecycle_methods(definition)
          Module.new do
            define_method(definition.attribute) { definition.status_of(self) }

            # A state record, or the clock, changes the status and leaves the model's
            # row as it was, so a cached row or page would go on showing the old one.
            define_method(:cache_version) { "#{super()}-#{definition.status_of(self)}" }

            # Rails destroys the has_one record in place before it saves a new one. A second
            # record for a state is refused, so it is built outside the association instead.
            definition.states.select(&:from).each do |state|
              { "build_#{state.record}" => :itself, "create_#{state.record}" => :save, "create_#{state.record}!" => :save! }.each do |builder, finish|
                define_method(builder) do |*arguments, &block|
                  if public_send(state.record)&.persisted?
                    definition.detached_record(self, state, *arguments, &block).tap(&finish)
                  else
                    super(*arguments, &block)
                  end
                end
              end
            end
          end
        end

        def define_lifecycle_scope(definition, state)
          if respond_to?(state.name)
            raise ArgumentError, "#{name}: lifecycle state :#{state.name} needs the scope #{name}.#{state.name}, and #{name} already has a method of that name"
          end

          scope state.name.to_sym, -> { definition.in_state(self, state) }
        end

        def guard_lifecycle_record(definition, state)
          reflect_on_association(state.record).klass.validate(on: :create) { definition.validate_entry(self, state) }
        end
    end
  end
end
