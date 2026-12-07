require "bigdecimal"

module Zugpferd
  # Converts model values into the text of XML elements for the writers.
  module ValueFormatter
    private

    # Writes a BigDecimal in plain notation without trailing zeros, e.g.
    # 100.50 as "100.5" and 100.00 as "100". Other values are written with
    # +to_s+.
    def format_decimal(value)
      return value.to_s unless value.is_a?(BigDecimal)

      value.to_s("F").sub(/\.?0+$/, "")
    end
  end
end
