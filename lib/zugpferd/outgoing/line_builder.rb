require_relative "line"
require_relative "line_allowance_charge"
require_relative "invoice_line_period"

module Zugpferd
  module Outgoing
    # Collects a line for {BillingDocumentBuilder#line}, so that its allowances,
    # charges and period are given inside the line they belong to.
    #
    # The builder holds no rules: {#to_line} hands everything to {Line.new},
    # and each allowance or charge is created by {LineAllowanceCharge.new}
    # where it is given, so a wrong value fails there.
    class LineBuilder
      # The attributes of {Line.new}, settable in the block as well
      attr_writer :id, :quantity, :unit_code, :net_amount, :net_price, :item_name, :vat_category,
        :price_base_quantity, :item_description, :sellers_item_identifier,
        :note, :object_identifier, :object_identifier_scheme

      # @param attributes [Hash] attributes of {Line.new}, except
      #   +allowance_charges+, which the block gives
      def initialize(**attributes)
        @allowance_charges = []
        @period = nil
        attributes.each { |name, value| public_send(:"#{name}=", value) }
      end

      # Adds an allowance (BG-27) of the line.
      #
      # @param attributes [Hash] attributes of {LineAllowanceCharge.new} but +charge+
      # @return [LineAllowanceCharge]
      def allowance(**attributes)
        add(LineAllowanceCharge.new(charge: false, **attributes))
      end

      # Adds a charge (BG-28) of the line.
      #
      # @param attributes [Hash] attributes of {LineAllowanceCharge.new} but +charge+
      # @return [LineAllowanceCharge]
      def charge(**attributes)
        add(LineAllowanceCharge.new(charge: true, **attributes))
      end

      # Sets the invoice line period (BG-26).
      #
      # @return [InvoiceLinePeriod]
      def period(start_date: nil, end_date: nil)
        @period = InvoiceLinePeriod.new(start_date: start_date, end_date: end_date)
      end

      # @return [Line]
      def to_line
        Line.new(
          id: @id, quantity: @quantity, unit_code: @unit_code, net_amount: @net_amount,
          net_price: @net_price, item_name: @item_name, vat_category: @vat_category,
          price_base_quantity: @price_base_quantity, item_description: @item_description,
          sellers_item_identifier: @sellers_item_identifier, note: @note,
          object_identifier: @object_identifier, object_identifier_scheme: @object_identifier_scheme,
          period: @period, allowance_charges: @allowance_charges
        )
      end

      private

      def add(entry)
        @allowance_charges << entry
        entry
      end
    end
  end
end
