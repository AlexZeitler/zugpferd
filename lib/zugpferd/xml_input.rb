require "nokogiri"

module Zugpferd
  # Turns the input of a reader into the root element it reads from.
  #
  # A reader accepts an XML string, which it parses strictly with the default
  # limits of libxml2, or a +Nokogiri::XML::Document+ that the caller parsed
  # with its own options. A document is used as it is: it is neither parsed
  # again nor modified.
  module XmlInput
    private

    # @param xml [String, Nokogiri::XML::Document] the XML to read
    # @return [Nokogiri::XML::Element] the root element
    # @raise [Nokogiri::XML::SyntaxError] if +xml+ is a String that is not well-formed XML
    # @raise [ArgumentError] if +xml+ is a document without a root element, or neither
    #   a String nor a document
    def root_element(xml)
      case xml
      when String
        Nokogiri::XML(xml) { |config| config.strict }.root
      when Nokogiri::XML::Document
        xml.root || raise(ArgumentError, "Nokogiri::XML::Document has no root element")
      else
        raise ArgumentError, "Expected a String or a Nokogiri::XML::Document, got #{xml.class}"
      end
    end
  end
end
