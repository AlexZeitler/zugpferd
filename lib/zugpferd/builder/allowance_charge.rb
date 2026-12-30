require_relative "../model/decimal"
require_relative "amount"
require_relative "vat_category"
require_relative "checked_copy"
require_relative "type_check"

module Zugpferd
  module Builder
    AllowanceCharge = Data.define(:charge, :amount, :vat_category, :base_amount, :percentage, :reason, :reason_code)

    # A document level allowance (BG-20) or charge (BG-21) of an outgoing
    # document, with its amounts as {Amount}s and its {VatCategory}.
    #
    # It exists apart from {Model::AllowanceCharge}, which also holds what a
    # reader found, so that its amounts and VAT category follow the rules
    # here. {BillingDocument} counts its amount into the totals and into the VAT
    # breakdown of its category.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] charge
    #   @return [Boolean] +true+ for a charge (BG-21), +false+ for an allowance (BG-20)
    # @!attribute [r] amount
    #   @return [BigDecimal] BT-92/BT-99 amount
    # @!attribute [r] vat_category
    #   @return [VatCategory] BT-95/BT-102 and BT-96/BT-103 VAT category and rate
    # @!attribute [r] base_amount
    #   @return [BigDecimal, nil] BT-93/BT-100 base amount
    # @!attribute [r] percentage
    #   @return [BigDecimal, nil] BT-94/BT-101 percentage
    # @!attribute [r] reason
    #   @return [String, nil] BT-97/BT-104 reason
    # @!attribute [r] reason_code
    #   @return [String, nil] BT-98/BT-105 reason code
    class AllowanceCharge
      include CheckedCopy

      # The rules of the amounts of an allowance (BG-20)
      ALLOWANCE_RULES = {amount: Rules::AmountRule::ALLOWANCE, base_amount: Rules::AmountRule::ALLOWANCE_BASE}.freeze

      # The rules of the amounts of a charge (BG-21)
      CHARGE_RULES = {amount: Rules::AmountRule::CHARGE, base_amount: Rules::AmountRule::CHARGE_BASE}.freeze

      # @raise [BusinessRuleError] if an amount has more than two decimals
      # @raise [ArgumentError] if +vat_category+ is no {VatCategory}
      def initialize(charge:, amount:, vat_category:, base_amount: nil, percentage: nil,
        reason: nil, reason_code: nil)
        rules = charge ? CHARGE_RULES : ALLOWANCE_RULES
        super(
          charge: charge, amount: Amount.coerce(rules[:amount], amount),
          vat_category: TypeCheck.check(:vat_category, vat_category, VatCategory),
          base_amount: Amount.coerce(rules[:base_amount], base_amount, required: false),
          percentage: Model::Decimal.coerce(:percentage, percentage), reason: reason, reason_code: reason_code
        )
      end

      # @return [BigDecimal] the amount as it counts into the totals and the
      #   VAT breakdown: negative for an allowance
      def signed_amount
        charge ? amount : -amount
      end

      # @return [Model::AllowanceCharge]
      def to_allowance_charge
        Model::AllowanceCharge.new(
          charge_indicator: charge, amount: amount, base_amount: base_amount,
          multiplier_factor: percentage, reason: reason, reason_code: reason_code,
          tax_category_code: vat_category.code, tax_percent: vat_category.rate
        )
      end
    end
  end
end
