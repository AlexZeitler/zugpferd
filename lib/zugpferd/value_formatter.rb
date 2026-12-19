require "bigdecimal"

module Zugpferd
  # Converts model values into the text of XML elements for the writers.
  module ValueFormatter
    # Most decimals of an amount (BR-DEC-01 to BR-DEC-28). No business rule
    # limits those of a price, a quantity or a percentage.
    AMOUNT_DECIMALS = 2

    private

    # Like {#format_decimal}, for an amount. A writer with +strict: true+
    # raises for one with more decimals than an amount may have, such as an
    # unrounded 10.005.
    #
    # @param business_term [String] the business term, for the error message
    # @raise [InvalidValueError] in strict mode, if +value+ is no decimal or
    #   has more than {AMOUNT_DECIMALS} decimals
    def format_amount(value, business_term)
      text = format_decimal(value)
      return text unless @strict

      decimal = begin
        BigDecimal(text)
      rescue ArgumentError
        nil
      end
      return text if decimal && decimal == decimal.round(AMOUNT_DECIMALS)

      raise InvalidValueError.new(business_term, text, "amount of at most #{AMOUNT_DECIMALS} decimals")
    end

    # The business term of an amount of a document level allowance or charge
    def allowance_charge_term(allowance_charge, amount)
      terms = allowance_charge.charge? ? Model::AllowanceCharge::CHARGE_TERMS : Model::AllowanceCharge::ALLOWANCE_TERMS
      terms.fetch(amount)
    end

    # Writes a BigDecimal or a Float in plain notation without trailing zeros,
    # e.g. 100.50 as "100.5", 100.00 as "100" and 1.0e-05 as "0.00001". Other
    # values are written with +to_s+.
    #
    # A Float is written with its first 15 significant digits (Float::DIG),
    # the ones it is exact to: 0.1 + 0.2 as "0.3" and not as
    # "0.30000000000000004".
    #
    # @raise [ArgumentError] if the value is NaN or infinite
    def format_decimal(value)
      decimal = case value
                when BigDecimal then value
                when Float then value.finite? ? BigDecimal(value, Float::DIG) : value
                else return value.to_s
                end
      raise ArgumentError, "Cannot write #{value} as a decimal" unless decimal.finite?

      decimal.to_s("F").sub(/\.?0+$/, "")
    end
  end
end
