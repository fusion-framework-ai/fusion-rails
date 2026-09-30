# frozen_string_literal: true

class Money::Sum
  include Comparable

  attr_reader :amounts # Hash<String, BigDecimal>

  def initialize(amounts = {})
    @amounts = amounts.freeze
  end

  def +(other)
    case other
    when nil
      return self
    when Money
      merge(other.currency => other.amount)
    when Money::Sum
      other.amounts.reduce(self) { |sum, (c, a)| sum + Money.new(a, c) }
    else
      raise TypeError, "#{other.class} can't be coerced into Money"
    end
  end

  def -(other)
    case other
    when Money
      self + Money.new(-other.amount, other.currency)
    when Money::Sum
      self + Money::Sum.new(other.amounts.transform_values(&:-@))
    else
      raise TypeError, "#{other.class} can't be coerced into Money"
    end
  end

  def coerce(other)
    raise TypeError, "#{other.class} can't be coerced into Money" unless other.is_a?(Numeric) && other.zero?

    [Money::Sum.new, self]
  end

  def to_money(target_currency: nil, rates: nil)
    if amounts.size == 1
      currency, amount = amounts.first
      Money.new(amount, currency)
    elsif target_currency && rates
      total = amounts.sum do |currency, amount|
        next amount if currency == target_currency

        rate = rates[currency] || raise(ArgumentError, "No rate for #{currency}")
        amount * BigDecimal(rate.to_s)
      end
      Money.new(total, target_currency)
    else
      raise Money::CurrencyMismatchError, "Sum contains multiple currencies: #{amounts.keys.join(', ')}"
    end
  end

  def ==(other)
    if other.is_a?(Money::Sum)
      amounts == other.amounts
    else
      begin
        to_money == other
      rescue Money::CurrencyMismatchError
        false
      end
    end
  end

  def <=>(other)
    to_money <=> other
  rescue Money::CurrencyMismatchError
    nil
  end

  def to_s
    parts = amounts.map { |currency, amount| Money.new(amount, currency).to_s }
    case parts.size
    when 0 then ''
    when 1 then parts.first
    when 2 then "#{parts[0]} and #{parts[1]}"
    else "#{parts[0..-2].join(', ')}, and #{parts[-1]}"
    end
  end

  def inspect
    pairs = amounts.map { |c, a| "#{c}: #{Money.new(a, c)}" }.join(', ')
    "#<Money::Sum {#{pairs}}>"
  end

  private

  def merge(new_amounts)
    merged = amounts.merge(new_amounts) { |_, old, new_val| old + new_val }
    merged.reject! { |_, v| v.zero? }
    Money::Sum.new(merged)
  end
end
