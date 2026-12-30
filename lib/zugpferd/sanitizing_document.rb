require "nokogiri"

module Zugpferd
  # The document the writers build. It cleans the text and the attribute
  # values of every element before they enter the tree, so that the output is
  # well-formed whatever a model holds:
  #
  # - a vertical tab and a form feed become a line feed. Word stores a manual
  #   line break as a vertical tab and a page break as a form feed
  # - every other character XML 1.0 does not allow (section 2.2, Char) is
  #   removed, e.g. a null byte or U+0002
  # - a value that is no valid text in its encoding raises, with the name of
  #   the element
  #
  # Nokogiri writes such a character as it is, and no parser reads the
  # document then. For a null byte it raises without naming the element.
  #
  # @example
  #   Nokogiri::XML::Builder.new({ encoding: "UTF-8" }, SanitizingDocument.new) { |xml| ... }
  class SanitizingDocument < Nokogiri::XML::Document
    # Written as a line feed
    LINE_BREAKS = /[\u000B\u000C]/

    # Everything but the characters XML 1.0 allows
    INVALID_CHARACTERS = /[^\u0009\u000A\u000D\u0020-\uD7FF\uE000-\uFFFD\u{10000}-\u{10FFFF}]/

    # The characters of a valid UTF-8 text as they are written: line breaks
    # of Word as a line feed, the characters XML does not allow removed
    #
    # @param text [String] valid UTF-8
    # @return [String]
    def self.characters(text)
      text.gsub(LINE_BREAKS, "\n").gsub(INVALID_CHARACTERS, "")
    end

    # The builder creates every element here, with its text and attributes.
    #
    # @raise [ArgumentError] if a text or an attribute value is no valid text
    #   in its encoding, e.g. Latin-1 bytes in a UTF-8 String
    def create_element(name, *contents_or_attrs, &block)
      cleaned = contents_or_attrs.map do |arg|
        case arg
        when Hash then arg.to_h { |key, value| [key, clean(value, "attribute #{key} of #{name}")] }
        else clean(arg, name)
        end
      end

      super(name, *cleaned, &block)
    end

    # For Builder#text and Builder#cdata, which create no element
    def create_text_node(string, &block)
      super(clean(string.to_s, "a text"), &block)
    end

    # (see #create_text_node)
    def create_cdata(string, &block)
      super(clean(string.to_s, "a CDATA section"), &block)
    end

    # The text as it is written, for a decision that depends on it.
    #
    # @param value [Object] anything but a String is returned as it is
    # @param place [String] what the error names
    # @raise [ArgumentError] if the text is no valid text in its encoding
    def clean(value, place)
      return value unless value.is_a?(String)

      self.class.characters(utf8(value, place))
    end

    private

    def utf8(value, place)
      text = (value.encoding == Encoding::UTF_8) ? value : value.encode(Encoding::UTF_8)
      return text if text.valid_encoding?

      raise ArgumentError, "Cannot write #{place}: its text is no valid UTF-8"
    rescue EncodingError
      raise ArgumentError, "Cannot write #{place}: its text is no valid #{value.encoding}"
    end
  end
end
