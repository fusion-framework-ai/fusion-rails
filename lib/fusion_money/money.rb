# frozen_string_literal: true

require 'active_support/core_ext/class/attribute'
require 'bigdecimal'

class Money
  class CurrencyMismatchError < StandardError; end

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

  def +(other)
    Money::Sum.new(currency => amount) + other
  end

  def -(other)
    Money::Sum.new(currency => amount) - other
  end

  def *(other)
    raise TypeError, "#{other.class} can't be coerced into Numeric" unless other.is_a?(Numeric)

    Money.new(amount * other, currency)
  end

  # sum starts from 0, so 0 + money has to work for line_items.sum(&:price).
  def coerce(other)
    raise TypeError, "#{other.class} can't be coerced into Money" unless other.is_a?(Numeric) && other.zero?

    [Money::Sum.new, self]
  end

  # Comparable turns <=> into <, >, between? and sort. Two currencies have no order,
  # so comparing them raises CurrencyMismatchError, not the ArgumentError Comparable
  # gives for nil. == is the exception: two currencies are unequal, never an error.
  def <=>(other)
    other = other.to_money if other.is_a?(Money::Sum)
    return nil unless other.is_a?(Money)
    raise CurrencyMismatchError, "#{currency} cannot be compared with #{other.currency}" unless currency == other.currency

    amount <=> other.amount
  end

  def ==(other)
    other = other.to_money if other.is_a?(Money::Sum)
    other.is_a?(Money) && currency == other.currency && amount == other.amount
  rescue CurrencyMismatchError
    false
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
    formatted = "#{formatted}.#{decimal.ljust(2, '0')}" if decimal && decimal != '0'
    "#{'−' if negative}#{prefix}#{formatted}"
  end

  def inspect
    "#<Money #{self}>"
  end

  # The shape a JSON body carries, stated rather than left to Object#as_json's
  # instance variables. The amount is a string: a decimal that must not be rounded.
  def as_json(*)
    { amount: amount, currency: currency }.as_json
  end
end
