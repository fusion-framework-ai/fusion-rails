# frozen_string_literal: true

require "active_support/concern"
require "active_support/core_ext/array/conversions"

module FusionClassification
  # Included into ActiveRecord::Base by the railtie.
  module Model
    extend ActiveSupport::Concern

    class_methods do
      # An attribute can be of several classifications, because kinds of data overlap:
      # a bank account's name is personal and financial.
      def classify(*attributes, as:)
        names = Array(as).map(&:to_sym)
        unknown = names - FusionClassification.treatments.keys

        if unknown.any?
          raise ArgumentError, "#{unknown.to_sentence} is not a classification of this application. " \
            "config.fusion_classification.treatments has #{FusionClassification.treatments.keys.to_sentence.presence || 'none'}."
        end

        @declared_classifications ||= {}
        attributes.each { @declared_classifications[it.to_sym] = @declared_classifications.fetch(it.to_sym, []) | names }
        FusionClassification.register(self)
      end

      # Read from the parent each time: a parent can classify an attribute after its
      # subclass has loaded.
      def classified_attributes
        inherited = superclass.respond_to?(:classified_attributes) ? superclass.classified_attributes : {}

        inherited.merge(@declared_classifications || {}) { |_attribute, inherited_names, declared_names| inherited_names | declared_names }
      end
    end
  end
end
