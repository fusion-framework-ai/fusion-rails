# frozen_string_literal: true

module FusionMoney
  module MoneyColumn
    def money_with_currency(name, precision: 10, scale: 2, **)
      decimal(:"#{name}_amount", precision: precision, scale: scale, **)
      string :"#{name}_currency"
    end
  end
end
