require_relative "collection"
require_relative "date_value"
require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # An invoice line (BG-25).
    class LineItem
      include Serializable

      # @return [String] BT-126 Line identifier
      # @return [BigDecimal] BT-129 Invoiced quantity
      # @return [String] BT-130 Unit of measure code
      # @return [BigDecimal] BT-131 Line extension amount
      # @return [String, nil] BT-127 Invoice line note
      # @return [String, nil] BT-128 Invoice line object identifier
      # @return [String, nil] BT-128-1 Invoice line object identifier scheme
      # @return [String, nil] BT-132 Referenced purchase order line reference
      # @return [String, nil] BT-133 Invoice line Buyer accounting reference
      # @return [Date, nil] BT-134 Invoice line period start date
      # @return [Date, nil] BT-135 Invoice line period end date
      # @return [Item, nil] BG-31 Item information
      # @return [Price, nil] BG-29 Price details
      attr_accessor :id, :unit_code, :note, :object_identifier,
        :object_identifier_scheme, :purchase_order_line_reference,
        :buyer_accounting_reference, :item, :price
      attr_reader :invoiced_quantity, :line_extension_amount,
        :period_start_date, :period_end_date

      # @return [Array<LineAllowanceCharge>] BG-27/BG-28 Allowances and charges of the line
      attr_reader :allowance_charges

      # @param id [String] BT-126 Line identifier
      # @param invoiced_quantity [String, BigDecimal] BT-129 Quantity
      # @param unit_code [String] BT-130 Unit of measure code
      # @param line_extension_amount [String, BigDecimal] BT-131 Line total
      # @param rest [Hash] additional attributes set via accessors
      def initialize(id:, invoiced_quantity:, unit_code:,
        line_extension_amount:, **rest)
        @id = id
        self.invoiced_quantity = invoiced_quantity
        @unit_code = unit_code
        self.line_extension_amount = line_extension_amount
        @allowance_charges = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def invoiced_quantity=(value)
        @invoiced_quantity = Decimal.coerce(:invoiced_quantity, value, required: true)
      end

      def line_extension_amount=(value)
        @line_extension_amount = Decimal.coerce(:line_extension_amount, value, required: true)
      end

      def period_start_date=(value)
        @period_start_date = DateValue.coerce(:period_start_date, value)
      end

      def period_end_date=(value)
        @period_end_date = DateValue.coerce(:period_end_date, value)
      end

      def allowance_charges=(value)
        @allowance_charges = Collection.check(:allowance_charges, value)
      end
    end
  end
end
