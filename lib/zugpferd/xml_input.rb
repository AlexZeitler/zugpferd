require "nokogiri"

module Zugpferd
  # The one place where the XML of an invoice is parsed: for the readers, the
  # converters and the invoice embedded in a PDF.
  #
  # A +Nokogiri::XML::Document+ that the caller parsed with its own options
  # is used as it is: it is neither parsed again nor modified. Anything else,
  # such as an XML string, an open file or the +Pathname+ of a file, is
  # parsed strictly: without recovering from malformed XML, without network
  # access and with the default limits of libxml2.
  #
  # A document type declaration is refused in either case. Neither UBL nor
  # CII has one, and an entity it declares is not resolved: the value would
  # be read as empty, without notice.
  module XmlInput
    # @param xml [String, IO, Pathname, Nokogiri::XML::Document] the XML to read
    # @return [Nokogiri::XML::Element] the root element
    # @raise [Nokogiri::XML::SyntaxError] if +xml+ is not a document and is not well-formed XML
    # @raise [DoctypeError] if +xml+ has a document type declaration
    # @raise [ArgumentError] if +xml+ is a document without a root element, or an HTML document
    def self.root(xml)
      # Also covers Nokogiri::HTML5::Document. The HTML parsers drop the
      # namespaces, so the reader would find nothing and return an empty model
      raise ArgumentError, "Expected an XML document, got #{xml.class}" if xml.is_a?(Nokogiri::HTML4::Document)

      document = xml.is_a?(Nokogiri::XML::Document) ? xml : Nokogiri::XML(xml) { |config| config.strict.nonet }
      raise DoctypeError if document.internal_subset

      document.root || raise(ArgumentError, "Nokogiri::XML::Document has no root element")
    end
  end
end
