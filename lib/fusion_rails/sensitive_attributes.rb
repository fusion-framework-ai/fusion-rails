# frozen_string_literal: true

require "active_support/concern"

module FusionRails
  # Every model's sensitive attributes together: where a value is written out, such as in
  # the message of an error, only its name is known.
  def self.sensitive_attributes
    ActiveRecord::Base.descendants.flat_map(&:sensitive_attributes).uniq
  end

  # Included into ActiveRecord::Base by the railtie.
  module SensitiveAttributes
    extend ActiveSupport::Concern

    class_methods do
      def treat_as_sensitive(*attributes)
        @declared_sensitive_attributes = (@declared_sensitive_attributes || []) | attributes.map(&:to_sym)
      end

      # Read from the parent each time: a parent can declare after its subclass has loaded.
      def sensitive_attributes
        inherited = superclass.respond_to?(:sensitive_attributes) ? superclass.sensitive_attributes : []

        inherited | (@declared_sensitive_attributes || [])
      end
    end
  end
end
