require "bigdecimal"
require_relative "../value_parser"

module Zugpferd
  module Model
    # Converts what is assigned to an amount, price, quantity or percentage of
    # a model, so that a model holds no other numbers than BigDecimal.
    module Decimal
      extend ValueParser

      # A String is read as the readers read the text of an element: digits
      # with a point as "10.50", ".5" or "1.", with at most
      # {ValueParser::MAX_DIGITS} digits and without an exponent. A short text
      # with one, "1.0e1000000", is a number of a million digits.
      #
      # A Float is taken with its first 15 significant digits (Float::DIG), the
      # ones it is exact to, so that 0.1 + 0.2 is 0.3 and not
      # 0.30000000000000004. One that needs more is rounded to them without an
      # error: 99999999999999.99 becomes 100000000000000. Such a number belongs
      # in a String or a BigDecimal, of which every digit is kept.
      #
      # Any other object is taken by its +to_s+, e.g. a value object around an
      # amount. No decimals are rounded off: a model also holds what a reader
      # finds in a document.
      #
      # @param name [Symbol] the attribute, for the error message
      # @param value [BigDecimal, Integer, Float, String, #to_s, nil]
      # @param required [Boolean] whether +nil+ raises
      # @return [BigDecimal, nil] +nil+ for +nil+
      # @raise [ArgumentError] if +value+ is no finite decimal
      def self.coerce(name, value, required: false)
        return nil if value.nil? && !required

        decimal = case value
                  when BigDecimal then value
                  when Integer then BigDecimal(value)
                  when Float then (BigDecimal(value, Float::DIG) if value.finite?)
                  else parse(value.to_s)
                  end
        return decimal if decimal&.finite?

        raise ArgumentError, "#{name} must be a decimal, got #{InvalidValueError.shorten(value.inspect)}"
      end

      # @return [BigDecimal, nil] +nil+ if +text+ is no decimal as the readers
      #   take it, also for a text that is no valid UTF-8
      def self.parse(text)
        parse_decimal(text, nil)
      rescue InvalidValueError, ArgumentError, EncodingError
        nil
      end
      private_class_method :parse
    end
  end
end
