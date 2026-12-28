require_relative "../model/decimal"

module Zugpferd
  module Outgoing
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
      # The rule of each price
      RULES = {"BT-146" => "BR-27"}.freeze

      # @param business_term [String] the price, a key of {RULES}
      # @param value [BigDecimal, Integer, Float, String]
      # @return [BigDecimal]
      # @raise [BusinessRuleError] if the price is negative
      # @raise [ArgumentError] if the value is no decimal
      # @raise [KeyError] if +business_term+ is no price
      def self.coerce(business_term, value)
        rule = RULES.fetch(business_term)
        decimal = Model::Decimal.coerce(business_term, value, required: true)
        return decimal unless decimal.negative?

        raise BusinessRuleError.new([rule], business_term, "a price is 0 or more", decimal.to_s("F"))
      end
    end
  end
end
