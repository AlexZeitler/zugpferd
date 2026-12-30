require "bigdecimal"
require_relative "finding"

module Zugpferd
  module Rules
    AmountRule = Data.define(:id, :business_term)

    # A rule that an amount has at most two decimals (BR-DEC-01 to
    # BR-DEC-28), as a closed set: one per amount of EN 16931, the same in the
    # UBL and the CII Schematron. A unit price is no such amount: it has no
    # limit (BT-146 to BT-148).
    #
    # It looks at the number, not at how it is written. The Schematron counts
    # the digits, so 10.000 breaks the rule in a document someone else wrote;
    # zugpferd writes it as 10.
    #
    # @!attribute [r] id
    #   @return [String] the rule, e.g. "BR-DEC-23"
    # @!attribute [r] business_term
    #   @return [String] e.g. "BT-131"
    class AmountRule
      # Nobody builds a rule of their own
      private_class_method :new, :[]

      # Most decimals of an amount
      DECIMALS = 2

      ALLOWANCE = new(id: "BR-DEC-01", business_term: "BT-92")
      ALLOWANCE_BASE = new(id: "BR-DEC-02", business_term: "BT-93")
      CHARGE = new(id: "BR-DEC-05", business_term: "BT-99")
      CHARGE_BASE = new(id: "BR-DEC-06", business_term: "BT-100")
      LINE_NET_TOTAL = new(id: "BR-DEC-09", business_term: "BT-106")
      ALLOWANCE_TOTAL = new(id: "BR-DEC-10", business_term: "BT-107")
      CHARGE_TOTAL = new(id: "BR-DEC-11", business_term: "BT-108")
      TOTAL_WITHOUT_VAT = new(id: "BR-DEC-12", business_term: "BT-109")
      VAT_TOTAL = new(id: "BR-DEC-13", business_term: "BT-110")
      TOTAL_WITH_VAT = new(id: "BR-DEC-14", business_term: "BT-112")
      VAT_TOTAL_IN_ACCOUNTING_CURRENCY = new(id: "BR-DEC-15", business_term: "BT-111")
      PREPAID = new(id: "BR-DEC-16", business_term: "BT-113")
      ROUNDING = new(id: "BR-DEC-17", business_term: "BT-114")
      DUE = new(id: "BR-DEC-18", business_term: "BT-115")
      TAXABLE = new(id: "BR-DEC-19", business_term: "BT-116")
      CATEGORY_VAT = new(id: "BR-DEC-20", business_term: "BT-117")
      LINE_NET = new(id: "BR-DEC-23", business_term: "BT-131")
      LINE_ALLOWANCE = new(id: "BR-DEC-24", business_term: "BT-136")
      LINE_ALLOWANCE_BASE = new(id: "BR-DEC-25", business_term: "BT-137")
      LINE_CHARGE = new(id: "BR-DEC-27", business_term: "BT-141")
      LINE_CHARGE_BASE = new(id: "BR-DEC-28", business_term: "BT-142")

      # Every amount rule, in the order of the rules
      ALL = [
        ALLOWANCE, ALLOWANCE_BASE, CHARGE, CHARGE_BASE, LINE_NET_TOTAL, ALLOWANCE_TOTAL, CHARGE_TOTAL,
        TOTAL_WITHOUT_VAT, VAT_TOTAL, TOTAL_WITH_VAT, VAT_TOTAL_IN_ACCOUNTING_CURRENCY, PREPAID, ROUNDING, DUE,
        TAXABLE, CATEGORY_VAT, LINE_NET, LINE_ALLOWANCE, LINE_ALLOWANCE_BASE, LINE_CHARGE, LINE_CHARGE_BASE
      ].freeze

      # @param amount [BigDecimal, nil]
      # @return [Finding, nil] nil if the amount keeps the rule, or is nil
      def finding(amount)
        return if amount.nil? || amount == amount.round(DECIMALS)

        Finding.new(rule: self, business_term: business_term,
          requirement: "an amount has at most #{DECIMALS} decimals", value: amount.to_s("F"))
      end

      # @raise [NoMethodError] always, see {ALL}
      def with(**)
        raise NoMethodError, "an amount rule is one of Rules::AmountRule::ALL and cannot be changed"
      end
    end
  end
end
