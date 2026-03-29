# frozen_string_literal: true

module Monetary
  extend ActiveSupport::Concern

  class_methods do
    def money(*attributes)
      attributes.each do |attribute|
        composed_of attribute,
                    class_name: 'Money',
                    mapping: [["#{attribute}_amount", 'amount'], ["#{attribute}_currency", 'currency']],
                    allow_nil: true,
                    converter: :parse
      end
    end
  end
end
