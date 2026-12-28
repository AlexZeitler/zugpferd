require_relative "../model/decimal"

module Zugpferd
  module Outgoing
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
      # Decimals an amount may have
      DECIMALS = 2

      # The rule of each amount
      RULES = {
        "BT-92" => "BR-DEC-01", "BT-93" => "BR-DEC-02",
        "BT-99" => "BR-DEC-05", "BT-100" => "BR-DEC-06",
        "BT-106" => "BR-DEC-09", "BT-107" => "BR-DEC-10", "BT-108" => "BR-DEC-11",
        "BT-109" => "BR-DEC-12", "BT-110" => "BR-DEC-13", "BT-111" => "BR-DEC-15",
        "BT-112" => "BR-DEC-14", "BT-113" => "BR-DEC-16", "BT-114" => "BR-DEC-17",
        "BT-115" => "BR-DEC-18", "BT-116" => "BR-DEC-19", "BT-117" => "BR-DEC-20",
        "BT-131" => "BR-DEC-23",
        "BT-136" => "BR-DEC-24", "BT-137" => "BR-DEC-25",
        "BT-141" => "BR-DEC-27", "BT-142" => "BR-DEC-28"
      }.freeze

      # Takes a value as {Model::Decimal.coerce} does and refuses a third
      # decimal. Trailing zeros are no decimals: 10.000 is 10.
      #
      # @param business_term [String] the amount, a key of {RULES}
      # @param value [BigDecimal, Integer, Float, String, nil]
      # @param required [Boolean] whether +nil+ raises
      # @return [BigDecimal, nil] +nil+ for +nil+ if not required
      # @raise [BusinessRuleError] if the amount has more than two decimals
      # @raise [ArgumentError] if the value is no decimal
      # @raise [KeyError] if +business_term+ is no amount
      def self.coerce(business_term, value, required: true)
        rule = RULES.fetch(business_term)
        decimal = Model::Decimal.coerce(business_term, value, required: required)
        return decimal if decimal.nil? || decimal == decimal.round(DECIMALS)

        raise BusinessRuleError.new([rule], business_term,
          "an amount has at most #{DECIMALS} decimals", decimal.to_s("F"))
      end
    end
  end
end
