# frozen_string_literal: true

require "active_support/core_ext/object/blank"
require "fusion_classification/model"
require "fusion_classification/railtie" if defined?(Rails::Railtie)

# What an application calls its kinds of data, and what is done with each. The names
# are the application's own, such as pii and financial, or sensitive and confidential.
# Only the treatments are fixed.
module FusionClassification
  # keep: the value is left as it is. mask: the value is replaced wherever a reader of
  # the classification writes it out.
  TREATMENTS = %i[ keep mask ].freeze

  @treatments = {}
  @models = []

  class << self
    attr_reader :treatments

    # Loads the models that are not loaded yet, where an application loads them one at
    # a time. A model nobody has named classifies nothing until then.
    attr_accessor :loader

    def treatments=(treatments)
      treatments = treatments.to_h { |name, treatment| [ name.to_sym, treatment.to_sym ] }
      unknown = treatments.values.uniq - TREATMENTS

      if unknown.any?
        raise ArgumentError, "#{unknown.to_sentence} is not a treatment of a classification. The treatments are #{TREATMENTS.to_sentence}."
      end

      @treatments = treatments.freeze
    end

    def register(model)
      @models |= [ model ]
    end

    # Before an application reloads its classes, which are then other objects.
    def reset
      @models = []
      @loaded = false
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

    def attributes_treated(treatment)
      classified_attributes.select { treatment_of(it) == treatment }
    end

    private
      def classifications_of(attribute)
        models.flat_map { it.classified_attributes.fetch(attribute.to_sym, []) }.uniq
      end

      def classified_attributes
        models.flat_map { it.classified_attributes.keys }.uniq
      end

      def models
        unless @loaded
          @loaded = true
          loader&.call
        end

        @models
      end
  end
end
