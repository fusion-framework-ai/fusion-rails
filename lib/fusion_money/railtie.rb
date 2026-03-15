# frozen_string_literal: true

module FusionMoney
  class Railtie < Rails::Railtie
    ActiveSupport.on_load(:active_record) do
      ActiveRecord::ConnectionAdapters::TableDefinition.prepend(FusionMoney::MoneyColumn)
      ActiveRecord::ConnectionAdapters::Table.prepend(FusionMoney::MoneyColumn)
    end
  end
end
