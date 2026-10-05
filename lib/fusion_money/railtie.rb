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

      # The model generator takes the defaults of its options (migration, test
      # framework) from the application's generator configuration when its class is
      # defined, and Rails configures the generators after the railties' blocks have
      # run. Loading the class here would fix those defaults to nothing, and
      # `rails generate model` would write the model file alone. So the class is
      # loaded, and the step added, once the configuration is in.
      Rails::Generators.singleton_class.prepend(FusionMoney::AfterConfiguration)
    end
  end
end
