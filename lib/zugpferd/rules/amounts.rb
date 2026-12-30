require_relative "rule"

module Zugpferd
  module Rules
    # The rules that an amount has at most two decimals (BR-DEC-01 to
    # BR-DEC-28), one per amount of EN 16931. A unit price is no such amount:
    # it may have more decimals, see {Values::NET_PRICE}.
    #
    # They look at the number, not at how it is written. The Schematron counts
    # the digits, so 10.000 breaks the rule in a document someone else wrote;
    # zugpferd writes it as 10.
    module Amounts
      # Most decimals of an amount
      DECIMALS = 2

      def self.rule(id, business_term)
        Rule.new(ids: [id], business_term: business_term, requirement: "an amount has at most #{DECIMALS} decimals") do |amount|
          amount.nil? || amount == amount.round(DECIMALS)
        end
      end
      private_class_method :rule

      ALLOWANCE = rule("BR-DEC-01", "BT-92")
      ALLOWANCE_BASE = rule("BR-DEC-02", "BT-93")
      CHARGE = rule("BR-DEC-05", "BT-99")
      CHARGE_BASE = rule("BR-DEC-06", "BT-100")
      LINE_NET_TOTAL = rule("BR-DEC-09", "BT-106")
      ALLOWANCE_TOTAL = rule("BR-DEC-10", "BT-107")
      CHARGE_TOTAL = rule("BR-DEC-11", "BT-108")
      TOTAL_WITHOUT_VAT = rule("BR-DEC-12", "BT-109")
      VAT_TOTAL = rule("BR-DEC-13", "BT-110")
      TOTAL_WITH_VAT = rule("BR-DEC-14", "BT-112")
      VAT_TOTAL_IN_ACCOUNTING_CURRENCY = rule("BR-DEC-15", "BT-111")
      PREPAID = rule("BR-DEC-16", "BT-113")
      ROUNDING = rule("BR-DEC-17", "BT-114")
      DUE = rule("BR-DEC-18", "BT-115")
      TAXABLE = rule("BR-DEC-19", "BT-116")
      CATEGORY_VAT = rule("BR-DEC-20", "BT-117")
      LINE_NET = rule("BR-DEC-23", "BT-131")
      LINE_ALLOWANCE = rule("BR-DEC-24", "BT-136")
      LINE_ALLOWANCE_BASE = rule("BR-DEC-25", "BT-137")
      LINE_CHARGE = rule("BR-DEC-27", "BT-141")
      LINE_CHARGE_BASE = rule("BR-DEC-28", "BT-142")

      # Every amount rule, in the order of the rules
      ALL = [
        ALLOWANCE, ALLOWANCE_BASE, CHARGE, CHARGE_BASE, LINE_NET_TOTAL, ALLOWANCE_TOTAL, CHARGE_TOTAL,
        TOTAL_WITHOUT_VAT, VAT_TOTAL, TOTAL_WITH_VAT, VAT_TOTAL_IN_ACCOUNTING_CURRENCY, PREPAID, ROUNDING, DUE,
        TAXABLE, CATEGORY_VAT, LINE_NET, LINE_ALLOWANCE, LINE_ALLOWANCE_BASE, LINE_CHARGE, LINE_CHARGE_BASE
      ].freeze
    end
  end
end
