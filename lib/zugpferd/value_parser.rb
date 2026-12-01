require "bigdecimal"

module Zugpferd
  # Converts the text of XML elements into Ruby values for the readers.
  #
  # The readers get files from third parties. A value that does not match
  # its XML data type raises {InvalidValueError} instead of being guessed.
  module ValueParser
    # Most digits a decimal may have. Larger values are rejected, so that a
    # small file cannot produce numbers whose string form needs gigabytes.
    MAX_DIGITS = 30

    # Lexical space of xsd:decimal, with the whitespace that the schema
    # collapses around it
    DECIMAL = /\A[ \t\r\n]*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))[ \t\r\n]*\z/

    private

    # @param str [String, nil] the element text
    # @param business_term [String] the business term, for the error message
    # @return [BigDecimal, nil] +nil+ if +str+ is +nil+
    # @raise [InvalidValueError] if +str+ is not an xsd:decimal or has more
    #   than {MAX_DIGITS} digits
    def parse_decimal(str, business_term)
      return nil if str.nil?

      match = DECIMAL.match(str)
      unless match && match[1].count("0-9") <= MAX_DIGITS
        raise InvalidValueError.new(business_term, str, "decimal of at most #{MAX_DIGITS} digits")
      end

      BigDecimal(normalize_decimal(match[1]))
    end

    # Writes "1." and ".5" as "1.0" and "0.5", so that the conversion does not
    # depend on which short forms Kernel#BigDecimal accepts
    def normalize_decimal(value)
      value = value.sub(/\A([+-]?)\./, '\10.')
      value.end_with?(".") ? "#{value}0" : value
    end
  end
end
