# frozen_string_literal: true

module FusionMoney
  # `price:money` in a generator command is a money attribute. The migration gets the
  # column pair, and the model gets `money :price`. `price:money_with_currency` is the
  # same thing under the name of the migration method.
  module GeneratedAttribute
    def valid_type?(type)
      %w[money money_with_currency].include?(type.to_s) || super
    end
  end

  module MoneyAttribute
    def initialize(name, type = nil, index_type = false, attr_options = {})
      type = :money_with_currency if type.to_s == 'money'
      super
    end

    def money?
      type == :money_with_currency
    end
  end

  # Thor runs the public methods of a generator in the order they are defined, and it
  # registers a method only when the class itself defines it. So the step is added with
  # class_eval, after the steps that write the model.
  module ModelGenerator
    def self.install(generator)
      return if generator.method_defined?(:declare_money_attributes)

      generator.class_eval do
        def declare_money_attributes
          names = attributes.select(&:money?).map { |attribute| ":#{attribute.name}" }
          return if names.empty?

          inject_into_class File.join('app/models', class_path, "#{file_name}.rb"), class_name, "  money #{names.join(', ')}\n"
        end
      end
    end
  end

  # The fixture template writes one key per attribute. A money attribute is two
  # columns, so its line becomes two, indented as the template indents the first.
  module Fixture
    def self.install(generator)
      generator.prepend(self) unless generator <= self
    end

    private

    def yaml_key_value(key, value)
      return super unless attributes.any? { |attribute| attribute.money? && attribute.name == key }

      "#{key}_amount: 9.99\n  #{key}_currency: #{Money.default_currency}"
    end
  end

  module AfterConfiguration
    def configure!(*)
      super
      require 'rails/generators/active_record/model/model_generator'
      require 'rails/generators/test_unit/model/model_generator'
      FusionMoney::ModelGenerator.install(ActiveRecord::Generators::ModelGenerator)
      FusionMoney::Fixture.install(TestUnit::Generators::ModelGenerator)
    end
  end
end
