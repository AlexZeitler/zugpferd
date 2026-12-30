require_relative "../model/decimal"
require_relative "amount"
require_relative "code"
require_relative "allowance_charge_rules"
require_relative "checked_copy"

module Zugpferd
  module Outgoing
    LineAllowanceCharge = Data.define(:charge, :amount, :base_amount, :percentage, :reason, :reason_code)

    # An allowance (BG-27) or charge (BG-28) of a line of an outgoing
    # document, with its amounts as {Amount}s.
    #
    # It exists apart from {Model::LineAllowanceCharge}, which also holds
    # what a reader found, so that its amounts follow {Amount} and it keeps
    # the rules of {AllowanceChargeRules}: a reason or reason code (BR-42,
    # BR-44), and an amount that fits its base amount and percentage. It has no VAT
    # category: that of the line applies. Its amount is part of the line net
    # amount (BT-131), which the caller gives.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] charge
    #   @return [Boolean] +true+ for a charge (BG-28), +false+ for an allowance (BG-27)
    # @!attribute [r] amount
    #   @return [BigDecimal] BT-136/BT-141 amount
    # @!attribute [r] base_amount
    #   @return [BigDecimal, nil] BT-137/BT-142 base amount
    # @!attribute [r] percentage
    #   @return [BigDecimal, nil] BT-138/BT-143 percentage
    # @!attribute [r] reason
    #   @return [String, nil] BT-139/BT-144 reason
    # @!attribute [r] reason_code
    #   @return [String, nil] BT-140/BT-145 reason code
    class LineAllowanceCharge
      include CheckedCopy

      # Business terms of an allowance (BG-27), and the rules of its reason
      ALLOWANCE_TERMS = {
        amount: "BT-136", base_amount: "BT-137", percentage: "BT-138", reason: "BT-139/BT-140", reason_code: "BT-140",
        reason_rules: %w[BR-42 BR-CO-23]
      }.freeze

      # Business terms of a charge (BG-28), and the rules of its reason
      CHARGE_TERMS = {
        amount: "BT-141", base_amount: "BT-142", percentage: "BT-143", reason: "BT-144/BT-145", reason_code: "BT-145",
        reason_rules: %w[BR-44 BR-CO-24]
      }.freeze

      # @raise [BusinessRuleError] if an amount has more than two decimals, or
      #   if there is neither a reason nor a reason code
      def initialize(charge:, amount:, base_amount: nil, percentage: nil, reason: nil, reason_code: nil)
        terms = charge ? CHARGE_TERMS : ALLOWANCE_TERMS
        super(
          charge: charge, amount: Amount.coerce(terms[:amount], amount),
          base_amount: Amount.coerce(terms[:base_amount], base_amount, required: false),
          percentage: Model::Decimal.coerce(:percentage, percentage), reason: reason, reason_code: reason_code
        )
        AllowanceChargeRules.check_reason(reason, reason_code, terms.fetch(:reason_rules), terms.fetch(:reason))
        AllowanceChargeRules.check_reason_code(reason_code, charge, terms.fetch(:reason_code))
      end

      # @return [Array<Finding>] the rules whose level depends on the
      #   specification identifier (BT-24), see {Finding}: an amount that does
      #   not fit its base amount and percentage (PEPPOL-EN16931-R040 to R042)
      def findings
        terms = charge ? CHARGE_TERMS : ALLOWANCE_TERMS
        [AllowanceChargeRules.percentage_finding(amount, base_amount, percentage, terms, charge ? "charge" : "allowance")].compact
      end

      # @return [Model::LineAllowanceCharge]
      def to_line_allowance_charge
        Model::LineAllowanceCharge.new(
          charge_indicator: charge, amount: amount, base_amount: base_amount,
          multiplier_factor: percentage, reason: reason, reason_code: reason_code
        )
      end
    end
  end
end
