require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Item information (BG-31).
    class Item
      include Serializable

      # @return [String] BT-153 Item name
      # @return [String, nil] BT-154 Item description
      # @return [String, nil] BT-155 Seller's item identifier
      # @return [String, nil] BT-151 Invoiced item VAT category code
      # @return [BigDecimal, nil] BT-152 Invoiced item VAT rate
      # @return [Array] BT-158 Item classification codes
      attr_accessor :name, :description, :sellers_identifier, :tax_category, :classification_codes
      attr_reader :tax_percent

      # @param name [String] BT-153 Item name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        @classification_codes = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def tax_percent=(value)
        @tax_percent = Decimal.coerce(:tax_percent, value)
      end
    end
  end
end
