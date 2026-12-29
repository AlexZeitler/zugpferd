require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Document level monetary totals (BG-22).
    class MonetaryTotals
      include Serializable

      # @return [BigDecimal] BT-106 Sum of invoice line net amounts
      # @return [BigDecimal] BT-109 Invoice total without VAT
      # @return [BigDecimal] BT-112 Invoice total with VAT
      # @return [BigDecimal] BT-115 Amount due for payment
      # @return [BigDecimal, nil] BT-113 Paid amount
      # @return [BigDecimal, nil] BT-114 Rounding amount
      # @return [BigDecimal, nil] BT-107 Sum of allowances on document level
      # @return [BigDecimal, nil] BT-108 Sum of charges on document level
      attr_reader :line_extension_amount, :tax_exclusive_amount,
                  :tax_inclusive_amount, :payable_amount,
                  :prepaid_amount, :payable_rounding_amount,
                  :allowance_total_amount, :charge_total_amount

      # @param line_extension_amount [String, BigDecimal] BT-106
      # @param tax_exclusive_amount [String, BigDecimal] BT-109
      # @param tax_inclusive_amount [String, BigDecimal] BT-112
      # @param payable_amount [String, BigDecimal] BT-115
      # @param rest [Hash] additional attributes set via accessors
      def initialize(line_extension_amount:, tax_exclusive_amount:,
                     tax_inclusive_amount:, payable_amount:, **rest)
        self.line_extension_amount = line_extension_amount
        self.tax_exclusive_amount = tax_exclusive_amount
        self.tax_inclusive_amount = tax_inclusive_amount
        self.payable_amount = payable_amount
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def line_extension_amount=(value)
        @line_extension_amount = Decimal.coerce(:line_extension_amount, value, required: true)
      end

      def tax_exclusive_amount=(value)
        @tax_exclusive_amount = Decimal.coerce(:tax_exclusive_amount, value, required: true)
      end

      def tax_inclusive_amount=(value)
        @tax_inclusive_amount = Decimal.coerce(:tax_inclusive_amount, value, required: true)
      end

      def payable_amount=(value)
        @payable_amount = Decimal.coerce(:payable_amount, value, required: true)
      end

      def prepaid_amount=(value)
        @prepaid_amount = Decimal.coerce(:prepaid_amount, value)
      end

      def payable_rounding_amount=(value)
        @payable_rounding_amount = Decimal.coerce(:payable_rounding_amount, value)
      end

      def allowance_total_amount=(value)
        @allowance_total_amount = Decimal.coerce(:allowance_total_amount, value)
      end

      def charge_total_amount=(value)
        @charge_total_amount = Decimal.coerce(:charge_total_amount, value)
      end
    end
  end
end
