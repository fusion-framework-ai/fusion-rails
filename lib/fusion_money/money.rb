# frozen_string_literal: true

require 'active_support/core_ext/class/attribute'
require 'bigdecimal'

class Money
  include Comparable

  CURRENCY_SYMBOLS = {
    'A$' => 'AUD', 'NZ$' => 'NZD', 'C$' => 'CAD', 'HK$' => 'HKD', 'S$' => 'SGD',
    '$' => 'USD', '£' => 'GBP', '€' => 'EUR', '¥' => 'JPY', '₹' => 'INR'
  }.freeze

  SYMBOLS_FOR_CURRENCY = CURRENCY_SYMBOLS.invert.freeze

  class_attribute :default_currency, default: 'USD'

  attr_reader :amount, :currency

  def initialize(amount, currency = self.class.default_currency)
    @amount = amount.nil? ? nil : BigDecimal(amount.to_s)
    @currency = currency
  end

  def self.parse(value)
    Parser.parse(value)
  end

  def <=>(other)
    return nil unless other.is_a?(Money) && currency == other.currency

    amount <=> other.amount
  end

  def eql?(other)
    self == other
  end

  def hash
    [amount, currency].hash
  end

  def to_s
    return '' if amount.nil?

    symbol = SYMBOLS_FOR_CURRENCY[currency]
    prefix = symbol || "#{currency} "
    negative = amount.negative?
    whole, decimal = amount.abs.to_s('F').split('.')
    formatted = whole.reverse.gsub(/(\d{3})(?=\d)/, '\\1,').reverse
    formatted = "#{formatted}.#{decimal}" if decimal && decimal != '0'
    "#{'−' if negative}#{prefix}#{formatted}"
  end

  def inspect
    "#<Money #{self}>"
  end
end
