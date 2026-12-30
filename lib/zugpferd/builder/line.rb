require_relative "../model/decimal"
require_relative "amount"
require_relative "unit_price"
require_relative "vat_category"
require_relative "invoice_line_period"
require_relative "line_allowance_charge"
require_relative "checked_copy"
require_relative "type_check"

module Zugpferd
  module Builder
    Line = Data.define(:id, :quantity, :unit_code, :net_amount, :net_price, :item_name, :vat_category,
      :price_base_quantity, :item_description, :sellers_item_identifier,
      :note, :object_identifier, :object_identifier_scheme, :period, :allowance_charges)

    # A line (BG-25) of an outgoing document.
    #
    # It exists apart from {Model::LineItem}, which also holds what a reader
    # found, so that each value follows its rule: the net amount is an
    # {Amount}, the net price a {UnitPrice}, the VAT a {VatCategory}, the
    # period an {InvoiceLinePeriod}.
    #
    # The VAT category is stated here and nowhere else: the item has none of
    # its own. The unit of the price base quantity (BT-150) is the unit of
    # the line (BT-130), which XRechnung requires (PEPPOL-EN16931-R130).
    #
    # The net amount is given, not calculated: quantity x price, plus charges
    # and minus allowances, has to be rounded, and how is the caller's
    # decision. It is checked against that sum with a slack of 0.02, as
    # XRechnung checks it (PEPPOL-EN16931-R120): a rounding of the caller
    # passes, a net amount that follows from other values does not.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] id
    #   @return [String] BT-126 line identifier
    # @!attribute [r] quantity
    #   @return [BigDecimal] BT-129 invoiced quantity
    # @!attribute [r] unit_code
    #   @return [String] BT-130 unit of measure code
    # @!attribute [r] net_amount
    #   @return [BigDecimal] BT-131 line net amount
    # @!attribute [r] net_price
    #   @return [BigDecimal] BT-146 item net price
    # @!attribute [r] item_name
    #   @return [String] BT-153 item name
    # @!attribute [r] vat_category
    #   @return [VatCategory] BT-151 and BT-152 VAT category and rate of the item
    # @!attribute [r] price_base_quantity
    #   @return [BigDecimal, nil] BT-149 item price base quantity
    # @!attribute [r] item_description
    #   @return [String, nil] BT-154 item description
    # @!attribute [r] sellers_item_identifier
    #   @return [String, nil] BT-155 seller's item identifier
    # @!attribute [r] note
    #   @return [String, nil] BT-127 line note
    # @!attribute [r] object_identifier
    #   @return [String, nil] BT-128 line object identifier
    # @!attribute [r] object_identifier_scheme
    #   @return [String, nil] BT-128-1 its scheme identifier
    # @!attribute [r] period
    #   @return [InvoiceLinePeriod, nil] BG-26 invoice line period
    # @!attribute [r] allowance_charges
    #   @return [Array<LineAllowanceCharge>] BG-27/BG-28 allowances and charges, frozen
    class Line
      include CheckedCopy

      # How far the net amount may lie from quantity x price + charges -
      # allowances, the slack of PEPPOL-EN16931-R120 for every currency but
      # HUF
      NET_AMOUNT_SLACK = BigDecimal("0.02")

      # @raise [BusinessRuleError] if the net amount has more than two
      #   decimals or lies more than {NET_AMOUNT_SLACK} from quantity x
      #   price + charges - allowances (PEPPOL-EN16931-R120), or if the net
      #   price is negative
      # @raise [ArgumentError] if +vat_category+ is no {VatCategory},
      #   +period+ no {InvoiceLinePeriod} or an allowance or charge no
      #   {LineAllowanceCharge}
      def initialize(id:, quantity:, unit_code:, net_amount:, net_price:, item_name:, vat_category:,
        price_base_quantity: nil, item_description: nil, sellers_item_identifier: nil,
        note: nil, object_identifier: nil, object_identifier_scheme: nil,
        period: nil, allowance_charges: [])
        super(
          id: id, quantity: Model::Decimal.coerce(:quantity, quantity, required: true), unit_code: unit_code,
          net_amount: Amount.coerce(Rules::AmountRule::LINE_NET, net_amount), net_price: UnitPrice.coerce("BT-146", net_price),
          item_name: item_name, vat_category: TypeCheck.check(:vat_category, vat_category, VatCategory),
          price_base_quantity: Model::Decimal.coerce(:price_base_quantity, price_base_quantity),
          item_description: item_description, sellers_item_identifier: sellers_item_identifier, note: note,
          object_identifier: object_identifier, object_identifier_scheme: object_identifier_scheme,
          period: TypeCheck.check(:period, period, InvoiceLinePeriod, optional: true),
          allowance_charges: TypeCheck.check_all(:allowance_charges, allowance_charges, LineAllowanceCharge)
        )
        check_net_amount
      end

      # @return [Model::LineItem]
      def to_line_item
        line = Model::LineItem.new(
          id: id, invoiced_quantity: quantity, unit_code: unit_code, line_extension_amount: net_amount,
          note: note, object_identifier: object_identifier, object_identifier_scheme: object_identifier_scheme,
          period_start_date: period&.start_date, period_end_date: period&.end_date
        )
        line.item = Model::Item.new(
          name: item_name, description: item_description, sellers_identifier: sellers_item_identifier,
          tax_category: vat_category.code, tax_percent: vat_category.rate
        )
        line.price = Model::Price.new(
          amount: net_price, base_quantity: price_base_quantity,
          base_quantity_unit_code: (unit_code if price_base_quantity)
        )
        line.allowance_charges = allowance_charges.map(&:to_line_allowance_charge)
        line
      end

      private

      # As PEPPOL-EN16931-R120 calculates it: a base quantity of 0 counts as 1
      def check_net_amount
        base_quantity = (price_base_quantity.nil? || price_base_quantity.zero?) ? 1 : price_base_quantity
        charges = allowance_charges.select(&:charge).sum(BigDecimal(0), &:amount)
        allowances = allowance_charges.reject(&:charge).sum(BigDecimal(0), &:amount)
        expected = (quantity * net_price / base_quantity) + charges - allowances
        return if (net_amount - expected).abs <= NET_AMOUNT_SLACK

        raise BusinessRuleError.new(["PEPPOL-EN16931-R120"], "BT-131",
          "the line net amount is quantity x net price / base quantity + charges - " \
          "allowances = #{expected.round(4).to_s("F")}, give or take " \
          "#{NET_AMOUNT_SLACK.to_s("F")}", net_amount.to_s("F"))
      end
    end
  end
end
