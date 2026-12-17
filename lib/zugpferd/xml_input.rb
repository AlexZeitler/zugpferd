require "nokogiri"

module Zugpferd
  # Turns the input of a reader into the root element it reads from.
  #
  # A reader accepts a +Nokogiri::XML::Document+ that the caller parsed with
  # its own options, and uses it as it is: it is neither parsed again nor
  # modified. Anything else, such as an XML string, an open file or the
  # +Pathname+ of a file, is handed to Nokogiri and parsed strictly with the
  # default limits of libxml2.
  module XmlInput
    private

    # @param xml [String, IO, Pathname, Nokogiri::XML::Document] the XML to read
    # @return [Nokogiri::XML::Element] the root element
    # @raise [Nokogiri::XML::SyntaxError] if +xml+ is not a document and is not well-formed XML
    # @raise [ArgumentError] if +xml+ is a document without a root element, or an HTML document
    def root_element(xml)
      case xml
      when Nokogiri::HTML4::Document
        # Also covers Nokogiri::HTML5::Document. The HTML parsers drop the
        # namespaces, so the reader would find nothing and return an empty model
        raise ArgumentError, "Expected an XML document, got #{xml.class}"
      when Nokogiri::XML::Document
        xml.root || raise(ArgumentError, "Nokogiri::XML::Document has no root element")
      else
        Nokogiri::XML(xml) { |config| config.strict }.root
      end
    end
  end
end
