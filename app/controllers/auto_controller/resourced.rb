class AutoController
  module Resourced
    extend ActiveSupport::Concern


    private

    def resource_scope
      return model.all unless scope

      result = instance_exec(&scope)
      case result
      when ActiveRecord::Relation
        result
      when ApplicationRecord
        result.public_send(collection_name_on(result.class))
      when Class
        parent_record ? nested_scope_on(result) : model.all
      else
        model.all
      end
    end

    def parent_record
      return unless scope

      result = instance_exec(&scope)
      return unless result.is_a?(Class) && result < ApplicationRecord

      parent_id = params[:"#{result.model_name.param_key}_id"]
      return @parent_record if @parent_record || parent_id.nil?

      # A child is reached through its parent, so the user must be able to see the parent.
      @parent_record = parent_relation(result).find(parent_id).tap { |parent| authorize_resource!(:visible, parent) }
    end

    # The parents this controller will nest under. A parent outside it is not found,
    # which is how a child that only exists for some of them says so.
    def parent_relation(parent_class)
      parent_scope ? instance_exec(parent_class, &parent_scope) : parent_class
    end

    # A parent holding many answers with its collection. A parent holding one has no
    # collection to ask, so its own declaration names the column to scope by.
    def nested_scope_on(parent_class)
      reflection = Auto::ModelIntrospection.nested_reflection_on(parent_class, holding: model)
      raise ArgumentError, "#{parent_class.name} declares no association to #{model.name}" unless reflection

      return parent_record.public_send(reflection.name) if reflection.collection?

      # A polymorphic has_one shares its foreign key with every other type, so the
      # type is half the answer.
      found = model.where(reflection.foreign_key => parent_record.id)
      reflection.type ? found.where(reflection.type => parent_record.class.name) : found
    end

    def collection_name_on(parent_class)
      Auto::ModelIntrospection.collection_name_on(parent_class, holding: model)
    end

    def resource
      instance_variable_get(:"@#{model.model_name.singular}")
    end

    def resource=(value)
      instance_variable_set(:"@#{model.model_name.singular}", value)
    end

    def resources
      instance_variable_get(:"@#{model.model_name.plural}")
    end

    def resources=(value)
      instance_variable_set(:"@#{model.model_name.plural}", value)
    end
  end
end
