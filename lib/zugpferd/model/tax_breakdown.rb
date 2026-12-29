require_relative "collection"
require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # VAT breakdown (BG-23).
    class TaxBreakdown
      include Serializable

      # @return [BigDecimal] BT-110 Invoice total VAT amount
      # @return [String, nil] Currency of BT-110 as a document states it. +nil+
      #   means the invoice currency (BT-5), which EN 16931 requires (BR-CO-15)
      # @return [Array<TaxSubtotal>] Individual VAT category breakdowns
      # @return [BigDecimal, nil] BT-111 Invoice total VAT amount in the VAT
      #   accounting currency (BT-6). Written only if the document has BT-6
      attr_accessor :currency_code
      attr_reader :tax_amount, :tax_amount_in_tax_currency, :subtotals

      # @param tax_amount [String, BigDecimal] BT-110 Total VAT amount
      # @param rest [Hash] additional attributes set via accessors
      def initialize(tax_amount:, **rest)
        self.tax_amount = tax_amount
        @subtotals = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def tax_amount=(value)
        @tax_amount = Decimal.coerce(:tax_amount, value, required: true)
      end

      def tax_amount_in_tax_currency=(value)
        @tax_amount_in_tax_currency = Decimal.coerce(:tax_amount_in_tax_currency, value)
      end

      def subtotals=(value)
        @subtotals = Collection.check(:subtotals, value)
      end
    end
  end
end
