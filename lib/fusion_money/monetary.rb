# frozen_string_literal: true

module Monetary
  extend ActiveSupport::Concern

  included do
    validate :amounts_parse
  end

  class_methods do
    def money(*attributes)
      attributes.each do |attribute|
        composed_of attribute,
                    class_name: 'Money',
                    mapping: [["#{attribute}_amount", 'amount'], ["#{attribute}_currency", 'currency']],
                    allow_nil: true,
                    converter: :parse
      end

      # composed_of defines its writer on the class itself, so this one is prepended in
      # front of it.
      prepend(Module.new do
        attributes.each do |attribute|
          # Text that is not an amount leaves the attribute blank and fails validation,
          # as a number column given "abc" does, rather than raising from the parser.
          define_method(:"#{attribute}=") do |value|
            money = Money.parse(value)
          rescue ArgumentError
            unparsed_amounts[attribute] = value
            super(nil)
          else
            unparsed_amounts.delete(attribute)
            super(money)
          end

          # What a form field shows, so the form comes back with the text as it was typed.
          define_method(:"#{attribute}_before_type_cast") do
            unparsed_amounts.fetch(attribute) { public_send(attribute) }
          end
        end
      end)
    end
  end

  def reload(*)
    @unparsed_amounts = nil
    super
  end

  private

  def unparsed_amounts
    @unparsed_amounts ||= {}
  end

  def amounts_parse
    unparsed_amounts.each_key { |attribute| errors.add(attribute, :not_an_amount) }
  end
end
