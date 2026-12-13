# frozen_string_literal: true

require "active_support/core_ext/object/blank"
require "fusion_classification/model"
require "fusion_classification/railtie" if defined?(Rails::Railtie)

# The names of an application's kinds of data are its own, such as personal and financial.
# Only the treatments are fixed.
module FusionClassification
  # keep: the value is left as it is. mask: the value is replaced wherever a reader of
  # the classification writes it out.
  TREATMENTS = %i[ keep mask ].freeze

  @treatments = {}
  @models = []

  class << self
    attr_reader :treatments

    def treatments=(treatments)
      treatments = treatments.to_h { |name, treatment| [ name.to_sym, treatment.respond_to?(:to_sym) ? treatment.to_sym : treatment ] }
      unknown = treatments.values.uniq - TREATMENTS

      if unknown.present?
        raise ArgumentError, "#{unknown.map(&:inspect).to_sentence} is not a treatment of a classification. The treatments are #{TREATMENTS.to_sentence}."
      end

      @treatments = treatments.freeze
    end

    def register(model)
      @models |= [ model ]
    end

    # Before an application reloads its classes, which are then other objects.
    def reset
      @models = []
    end

    def attributes_treated(treatment)
      attribute_names.select { treatment_of(it) == treatment.to_sym }
    end

    # An attribute is masked when any of its classifications is, in any model: where a
    # value is written out, only its name is known.
    def treatment_of(attribute)
      names = classifications_of(attribute)

      if names.any? { treatments[it] == :mask }
        :mask
      elsif names.any?
        :keep
      end
    end

    private
      def attribute_names
        @models.flat_map { it.classified_attributes.keys }.uniq
      end

      def classifications_of(attribute)
        @models.flat_map { it.classified_attributes.fetch(attribute.to_sym, []) }.uniq
      end
  end
end
