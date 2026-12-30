require_relative "../model/decimal"
require_relative "../rules/values"
require_relative "rule_check"

module Zugpferd
  module Builder
    # A price per unit in an outgoing document is 0 or more, with any number
    # of decimals.
    #
    # Why it exists: a price is no amount. An amount has at most two decimals
    # (see {Amount}), a price may have more, e.g. 0.00125 EUR per kWh, but it
    # may not be negative (BR-27). As two BigDecimals they look the same.
    #
    # Benefit: the one place of the price rules, apart from those of an
    # amount. It refuses a discount written as a negative price, which
    # belongs in a line allowance (BG-27) or a negative quantity.
    module UnitPrice
      # @param value [BigDecimal, Integer, Float, String]
      # @return [BigDecimal]
      # @raise [BusinessRuleError] if the price is negative
      # @raise [ArgumentError] if the value is no decimal
      def self.coerce(value)
        rule = Rules::Values::NET_PRICE
        RuleCheck.check(rule, Model::Decimal.coerce(rule.business_term, value, required: true))
      end
    end
  end
end
