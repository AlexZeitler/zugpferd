require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Price details (BG-29).
    class Price
      include Serializable

      # @return [BigDecimal] BT-146 Item net price
      # @return [BigDecimal, nil] BT-147 Item price discount
      # @return [BigDecimal, nil] BT-148 Item gross price
      # @return [BigDecimal, nil] BT-149 Item price base quantity
      # @return [String, nil] BT-150 Item price base quantity unit of measure code
      attr_accessor :base_quantity_unit_code
      attr_reader :amount, :discount_amount, :gross_amount, :base_quantity

      # @param amount [String, BigDecimal] BT-146 Item net price
      # @param rest [Hash] additional attributes set via accessors
      def initialize(amount:, **rest)
        self.amount = amount
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def amount=(value)
        @amount = Decimal.coerce(:amount, value, required: true)
      end

      def discount_amount=(value)
        @discount_amount = Decimal.coerce(:discount_amount, value)
      end

      def gross_amount=(value)
        @gross_amount = Decimal.coerce(:gross_amount, value)
      end

      def base_quantity=(value)
        @base_quantity = Decimal.coerce(:base_quantity, value)
      end
    end
  end
end
