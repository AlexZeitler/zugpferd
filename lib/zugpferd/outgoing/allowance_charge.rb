require_relative "../model/decimal"
require_relative "amount"
require_relative "code"
require_relative "allowance_charge_rules"
require_relative "vat_category"
require_relative "checked_copy"
require_relative "type_check"

module Zugpferd
  module Outgoing
    AllowanceCharge = Data.define(:charge, :amount, :vat_category, :base_amount, :percentage, :reason, :reason_code)

    # A document level allowance (BG-20) or charge (BG-21) of an outgoing
    # document, with its amounts as {Amount}s and its {VatCategory}.
    #
    # It exists apart from {Model::AllowanceCharge}, which also holds what a
    # reader found, so that its amounts and VAT category follow the rules
    # here, and those of {AllowanceChargeRules}: a reason or reason code
    # (BR-33, BR-38), and an amount that fits its base amount and percentage. {BillingDocument} counts its amount into the totals and into the VAT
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

      # Business terms of an allowance (BG-20), and the rules of its reason
      ALLOWANCE_TERMS = {
        amount: "BT-92", base_amount: "BT-93", percentage: "BT-94", reason: "BT-97/BT-98", reason_code: "BT-98",
        reason_rules: %w[BR-33 BR-CO-21]
      }.freeze

      # Business terms of a charge (BG-21), and the rules of its reason
      CHARGE_TERMS = {
        amount: "BT-99", base_amount: "BT-100", percentage: "BT-101", reason: "BT-104/BT-105", reason_code: "BT-105",
        reason_rules: %w[BR-38 BR-CO-22]
      }.freeze

      # @raise [BusinessRuleError] if an amount has more than two decimals, or
      #   if there is neither a reason nor a reason code
      # @raise [ArgumentError] if +vat_category+ is no {VatCategory}
      def initialize(charge:, amount:, vat_category:, base_amount: nil, percentage: nil,
        reason: nil, reason_code: nil)
        terms = charge ? CHARGE_TERMS : ALLOWANCE_TERMS
        super(
          charge: charge, amount: Amount.coerce(terms[:amount], amount),
          vat_category: TypeCheck.check(:vat_category, vat_category, VatCategory),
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
