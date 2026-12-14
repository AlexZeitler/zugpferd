require "bigdecimal"
require "date"

module Zugpferd
  # Converts the text of XML elements into decimals, dates, booleans and
  # binary data for the readers.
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

    # xsd:date with a four-digit year, as UBL uses it. There is no year 0000.
    # The optional time zone is checked and then dropped: a date stays the
    # same calendar day
    XSD_DATE = /\A[ \t\r\n]*((?!0000)[0-9]{4})-([0-9]{2})-([0-9]{2})
                (?:Z|[+-](?:(?:0[0-9]|1[0-3]):[0-5][0-9]|14:00))?[ \t\r\n]*\z/x

    # CII date format 102: CCYYMMDD
    DATE_102 = /\A[ \t\r\n]*((?!0000)[0-9]{4})([0-9]{2})([0-9]{2})[ \t\r\n]*\z/

    # Lexical space of xsd:boolean; the first group matches for true
    BOOLEAN = /\A[ \t\r\n]*(?:(true|1)|false|0)[ \t\r\n]*\z/

    private

    # The helpers up to {#value} look up elements by XPath. The including
    # class defines +namespaces+, the prefixes its XPath expressions use.

    # @return [String, nil] the text of the element at +xpath+ below +node+,
    #   +nil+ if the element is missing
    def text(node, xpath)
      node.at_xpath(xpath, namespaces)&.text
    end

    # Like {#parse_decimal}, for the element at +xpath+ below +node+.
    # +nil+ if +node+ or the element is missing.
    def decimal(node, xpath, business_term)
      parse_decimal(value(node, xpath, business_term), business_term)
    end

    # Like {#parse_required_decimal}, for the element at +xpath+ below +node+.
    def required_decimal(node, xpath, business_term)
      parse_required_decimal(value(node, xpath, business_term), business_term)
    end

    # Text of the element at +xpath+ below +node+ for a decimal, date or
    # boolean, see {#simple_text}; +nil+ if +node+ or the element is missing
    def value(node, xpath, business_term)
      simple_text(node&.at_xpath(xpath, namespaces), business_term)
    end

    # The text of an element that holds a decimal, a date or a boolean. Such
    # an element has no child elements. Nokogiri joins the text of all
    # descendants, so that <tt>1<x>2</x>3</tt> would be read as 123.
    #
    # @param element [Nokogiri::XML::Element, nil]
    # @param business_term [String] the business term, for the error message
    # @return [String, nil] +nil+ if +element+ is +nil+
    # @raise [InvalidValueError] if +element+ has child elements
    def simple_text(element, business_term)
      return nil if element.nil?
      return element.text if element.element_children.empty?

      raise InvalidValueError.new(business_term, element.text, "value without child elements")
    end

    # @param str [String, nil] the element text, +nil+ if the element is missing
    # @param business_term [String] the business term or group, for the error message
    # @return [Boolean]
    # @raise [MissingValueError] if +str+ is +nil+
    # @raise [InvalidValueError] if +str+ is not an xsd:boolean
    def parse_required_boolean(str, business_term)
      raise MissingValueError.new(business_term) if str.nil?

      match = BOOLEAN.match(str)
      raise InvalidValueError.new(business_term, str, "boolean (true, false, 1 or 0)") unless match

      !match[1].nil?
    end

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

    # Like {#parse_decimal}, for a decimal the document must contain.
    #
    # @param str [String, nil] the element text, +nil+ if the element is missing
    # @param business_term [String] the business term, for the error message
    # @return [BigDecimal]
    # @raise [MissingValueError] if +str+ is +nil+
    # @raise [InvalidValueError] as {#parse_decimal}
    def parse_required_decimal(str, business_term)
      raise MissingValueError.new(business_term) if str.nil?

      parse_decimal(str, business_term)
    end

    # @param str [String, nil] the element text
    # @param business_term [String] the business term, for the error message
    # @return [Date, nil] +nil+ if +str+ is +nil+
    # @raise [InvalidValueError] if +str+ is not an xsd:date with a four-digit
    #   year, or names a day that does not exist in the Gregorian calendar
    def parse_xsd_date(str, business_term)
      parse_date_with(XSD_DATE, str, business_term, "date (YYYY-MM-DD)")
    end

    # @param str [String, nil] the element text
    # @param business_term [String] the business term, for the error message
    # @return [Date, nil] +nil+ if +str+ is +nil+
    # @raise [InvalidValueError] if +str+ is not exactly eight digits, or
    #   names a day that does not exist
    def parse_date_102(str, business_term)
      parse_date_with(DATE_102, str, business_term, "date in format 102 (YYYYMMDD)")
    end

    # Decodes an xsd:base64Binary element strictly. XML whitespace is allowed
    # inside xsd:base64Binary and stripped before decoding.
    #
    # @param str [String, nil] the element text
    # @param business_term [String] the business term, for the error message
    # @return [String, nil] decoded binary bytes, or +nil+ if +str+ is +nil+
    # @raise [InvalidValueError] if +str+ is not valid xsd:base64Binary
    def parse_base64(str, business_term)
      return nil if str.nil?

      str.delete(" \t\r\n").unpack1("m0")
    rescue ArgumentError
      raise InvalidValueError.new(business_term, str, "base64Binary")
    end

    def parse_date_with(pattern, str, business_term, expected)
      return nil if str.nil?

      match = pattern.match(str)
      raise InvalidValueError.new(business_term, str, expected) unless match

      # XML dates are Gregorian throughout. Without Date::GREGORIAN, Ruby
      # reads days before 1582-10-15 in the Julian calendar and knows no
      # 1582-10-05 to 1582-10-14
      Date.new(*match.captures.map { |part| Integer(part, 10) }, Date::GREGORIAN)
    rescue Date::Error
      raise InvalidValueError.new(business_term, str, expected)
    end

    # Writes "1." and ".5" as "1.0" and "0.5", so that the conversion does not
    # depend on which short forms Kernel#BigDecimal accepts
    def normalize_decimal(value)
      value = value.sub(/\A(?<sign>[+-]?)\./, '\k<sign>0.')
      value.end_with?(".") ? "#{value}0" : value
    end
  end
end
