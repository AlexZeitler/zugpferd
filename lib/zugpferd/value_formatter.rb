require "bigdecimal"

module Zugpferd
  # Converts model values into the text of XML elements for the writers.
  module ValueFormatter
    private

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
    # Also +ValueFormatter.format_decimal+, for the JSON of the models
    # (Model::Serializable), so that it writes a decimal as the writers do
    module_function :format_decimal
  end
end
