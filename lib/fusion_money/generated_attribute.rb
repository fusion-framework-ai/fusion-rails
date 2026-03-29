# frozen_string_literal: true

module FusionMoney
  module GeneratedAttribute
    def valid_type?(type)
      type.to_s == 'money_with_currency' || super
    end
  end
end
