# frozen_string_literal: true

require "active_support/concern"
require "active_support/core_ext/array/conversions"

module FusionClassification
  # Included into ActiveRecord::Base by the railtie. Gives every model `classify`.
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

        @classified_attributes = classified_attributes.merge(
          attributes.to_h { [ it.to_sym, classified_attributes.fetch(it.to_sym, []) | names ] }
        )
        FusionClassification.register(self)
      end

      # A subclass answers with what it inherits until it classifies an attribute itself.
      def classified_attributes
        @classified_attributes || (superclass.respond_to?(:classified_attributes) ? superclass.classified_attributes : {})
      end
    end
  end
end
