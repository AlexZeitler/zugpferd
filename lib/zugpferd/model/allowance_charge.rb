require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Document-level allowance (BG-20) or charge (BG-21).
    #
    # @example Create a charge
    #   charge = AllowanceCharge.new(charge_indicator: true, amount: "50.00")
    #   charge.charge? # => true
    #
    # @example Create an allowance
    #   allowance = AllowanceCharge.new(charge_indicator: false, amount: "10.00")
    #   allowance.allowance? # => true
    class AllowanceCharge
      include Serializable

      # The charge indicator has no business term of its own; it tells the
      # groups of allowances (BG-20) and charges (BG-21) apart
      INDICATOR_TERM = "BG-20/BG-21"

      # Business terms of an allowance (BG-20)
      ALLOWANCE_TERMS = {
        amount: "BT-92", base_amount: "BT-93", multiplier_factor: "BT-94", tax_category_code: "BT-95",
        tax_percent: "BT-96", reason_code: "BT-98",
      }.freeze

      # Business terms of a charge (BG-21)
      CHARGE_TERMS = {
        amount: "BT-99", base_amount: "BT-100", multiplier_factor: "BT-101", tax_category_code: "BT-102",
        tax_percent: "BT-103", reason_code: "BT-105",
      }.freeze

      # @return [Boolean] +true+ for charge (BG-21), +false+ for allowance (BG-20)
      # @return [String, nil] BT-97/BT-104 Allowance/charge reason
      # @return [String, nil] BT-98/BT-105 Allowance/charge reason code
      # @return [BigDecimal] BT-92/BT-99 Allowance/charge amount
      # @return [BigDecimal, nil] BT-93/BT-100 Base amount
      # @return [BigDecimal, nil] BT-94/BT-101 Percentage
      # @return [String, nil] BT-95/BT-102 Tax category code
      # @return [BigDecimal, nil] BT-96/BT-103 Tax rate
      # @return [String, nil] Currency of the amounts as a document states it.
      #   +nil+ means the invoice currency (BT-5)
      attr_accessor :charge_indicator, :reason, :reason_code, :tax_category_code, :currency_code
      attr_reader :amount, :base_amount, :multiplier_factor, :tax_percent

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

      def tax_percent=(value)
        @tax_percent = Decimal.coerce(:tax_percent, value)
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
