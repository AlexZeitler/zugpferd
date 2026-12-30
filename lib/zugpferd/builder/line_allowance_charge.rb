require_relative "../model/decimal"
require_relative "amount"
require_relative "checked_copy"

module Zugpferd
  module Builder
    LineAllowanceCharge = Data.define(:charge, :amount, :base_amount, :percentage, :reason, :reason_code)

    # An allowance (BG-27) or charge (BG-28) of a line of an outgoing
    # document, with its amounts as {Amount}s.
    #
    # It exists apart from {Model::LineAllowanceCharge}, which also holds
    # what a reader found, so that its amounts follow {Amount}. It has no VAT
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

      # The rules of the amounts of an allowance (BG-27)
      ALLOWANCE_RULES = {amount: Rules::AmountRule::LINE_ALLOWANCE, base_amount: Rules::AmountRule::LINE_ALLOWANCE_BASE}.freeze

      # The rules of the amounts of a charge (BG-28)
      CHARGE_RULES = {amount: Rules::AmountRule::LINE_CHARGE, base_amount: Rules::AmountRule::LINE_CHARGE_BASE}.freeze

      # @raise [BusinessRuleError] if an amount has more than two decimals
      def initialize(charge:, amount:, base_amount: nil, percentage: nil, reason: nil, reason_code: nil)
        rules = charge ? CHARGE_RULES : ALLOWANCE_RULES
        super(
          charge: charge, amount: Amount.coerce(rules[:amount], amount),
          base_amount: Amount.coerce(rules[:base_amount], base_amount, required: false),
          percentage: Model::Decimal.coerce(:percentage, percentage), reason: reason, reason_code: reason_code
        )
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
