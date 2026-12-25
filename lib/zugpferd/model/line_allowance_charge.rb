require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Allowance (BG-27) or charge (BG-28) of an invoice line.
    #
    # Unlike the document-level {AllowanceCharge} it has no VAT category and
    # rate: those of the item (BT-151, BT-152) apply. The amount is already
    # part of the line total (BT-131). Nothing here calculates or checks that.
    #
    # @example 10 % off a line of 10 x 100.00, whose line total is 900.00
    #   line.allowance_charges << LineAllowanceCharge.new(
    #     charge_indicator: false, amount: "100.00", base_amount: "1000.00",
    #     multiplier_factor: "10", reason_code: "95", reason: "Discount"
    #   )
    class LineAllowanceCharge
      include Serializable

      # The charge indicator has no business term of its own; it tells the
      # groups of allowances (BG-27) and charges (BG-28) apart
      INDICATOR_TERM = "BG-27/BG-28"

      # Business terms of an allowance (BG-27)
      ALLOWANCE_TERMS = {
        amount: "BT-136", base_amount: "BT-137", multiplier_factor: "BT-138", reason_code: "BT-140",
      }.freeze

      # Business terms of a charge (BG-28)
      CHARGE_TERMS = {
        amount: "BT-141", base_amount: "BT-142", multiplier_factor: "BT-143", reason_code: "BT-145",
      }.freeze

      # @return [Boolean] +true+ for charge (BG-28), +false+ for allowance (BG-27)
      # @return [String, nil] BT-139/BT-144 Allowance/charge reason
      # @return [String, nil] BT-140/BT-145 Allowance/charge reason code
      # @return [BigDecimal] BT-136/BT-141 Allowance/charge amount
      # @return [BigDecimal, nil] BT-137/BT-142 Base amount
      # @return [BigDecimal, nil] BT-138/BT-143 Percentage
      attr_accessor :charge_indicator, :reason, :reason_code
      attr_reader :amount, :base_amount, :multiplier_factor

      # @param charge_indicator [Boolean] +true+ for charge, +false+ for allowance
      # @param amount [String, BigDecimal] Allowance/charge amount
      # @param rest [Hash] additional attributes set via accessors
      def initialize(charge_indicator:, amount:, **rest)
        @charge_indicator = charge_indicator
        self.amount = amount
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def amount=(value)
        @amount = Decimal.coerce(:amount, value, required: true)
      end

      def base_amount=(value)
        @base_amount = Decimal.coerce(:base_amount, value)
      end

      def multiplier_factor=(value)
        @multiplier_factor = Decimal.coerce(:multiplier_factor, value)
      end

      # @return [Boolean] whether this is a charge
      def charge?
        charge_indicator
      end

      # @return [Boolean] whether this is an allowance
      def allowance?
        !charge_indicator
      end
    end
  end
end
