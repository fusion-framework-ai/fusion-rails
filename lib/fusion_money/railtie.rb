# frozen_string_literal: true

module FusionMoney
  class Railtie < Rails::Railtie
    ActiveSupport.on_load(:active_record) do
      ActiveRecord::ConnectionAdapters::TableDefinition.prepend(FusionMoney::MoneyColumn)
      ActiveRecord::ConnectionAdapters::Table.prepend(FusionMoney::MoneyColumn)
    end

    generators do
      require 'rails/generators/generated_attribute'
      require 'fusion_money/generated_attribute'
      Rails::Generators::GeneratedAttribute.singleton_class.prepend(FusionMoney::GeneratedAttribute)
      Rails::Generators::GeneratedAttribute.prepend(FusionMoney::MoneyAttribute)

      require 'rails/generators/active_record/model/model_generator'
      FusionMoney::ModelGenerator.install(ActiveRecord::Generators::ModelGenerator)
    end
  end
end
