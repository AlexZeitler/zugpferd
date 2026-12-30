require_relative "../model/decimal"
require_relative "../rules/amount_rule"

module Zugpferd
  module Builder
    # An amount of money in an outgoing document has at most two decimals.
    #
    # Why it exists: EN 16931 allows no more for any amount (BR-DEC-01 to
    # BR-DEC-28), and an amount from a calculation often has more: 3 x 3.335
    # is 10.005. A writer would write it, and the recipient's validator would
    # reject the invoice.
    #
    # Benefit: the one place of that rule. An amount is refused where it is
    # given, with its business term and rule. With every amount at two
    # decimals, the totals that {BillingDocument} derives from them are exact.
    #
    # A price is no amount and may have more decimals, see {UnitPrice}.
    module Amount
      # @param rule [Rules::AmountRule] the rule of the amount
      # @param value [BigDecimal, Integer, String, Float, nil] the amount
      # @param required [Boolean] whether +nil+ raises
      # @return [BigDecimal, nil]
      # @raise [BusinessRuleError] if the amount has more than two decimals
      # @raise [ArgumentError] if +value+ is no decimal
      def self.coerce(rule, value, required: true)
        decimal = Model::Decimal.coerce(rule.business_term, value, required: required)
        finding = rule.finding(decimal)
        raise finding.to_error if finding

        decimal
      end
    end
  end
end
