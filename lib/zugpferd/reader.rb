require_relative "syntax_binding"
require_relative "xml_input"

module Zugpferd
  # Reads an invoice in any syntax zugpferd knows, the counterpart of the
  # {Builder}. It finds the {SyntaxBinding} by the root element and hands the
  # XML to its reader, {UBL::Reader} or {CII::Reader}.
  #
  # It checks no rule: we cannot control what someone else sends, and an
  # invoice that breaks a rule has to be readable to be checked or rejected.
  # A missing value is nil, a wrong one is kept. It refuses what is no
  # invoice in the syntax: XML that is not well-formed, and a value that is
  # not of its XML data type.
  #
  # @example
  #   reading = Zugpferd::Reader.read(File.read("invoice.xml"))
  #   reading.document  # => #<Zugpferd::Model::Invoice ...>
  #   reading.syntax    # => Zugpferd::SyntaxBinding::CII_D16B
  #   reading.unread    # => [] if everything in it was read
  #
  # @example Checking it, if wanted
  #   Zugpferd::Rules.check(reading.to_document, reading.syntax)
  module Reader
    # An element of the XML with a value that no business term took, e.g. one
    # of an extension, or a second one where EN 16931 has a place for one
    #
    # @!attribute [r] path
    #   @return [String] the XPath of the element, as Nokogiri states it
    # @!attribute [r] name
    #   @return [String] the name of the element
    # @!attribute [r] value
    #   @return [String] its text
    Unread = Data.define(:path, :name, :value)

    # What a reader found
    #
    # @!attribute [r] document
    #   @return [Model::BillingDocument]
    # @!attribute [r] syntax
    #   @return [SyntaxBinding]
    # @!attribute [r] unread
    #   @return [Array<Unread>] what the invoice holds and +document+ does not
    Reading = Data.define(:document, :syntax, :unread) do
      # @return [Zugpferd::Document] the document for {Rules.check}
      def to_document
        Conversion::DocumentAdapter.document(document)
      end
    end

    # @param xml [String, IO, Pathname, Nokogiri::XML::Document] UBL or CII XML, see {XmlInput}
    # @return [Reading]
    # @raise [UnknownSyntaxError] if the root element is of neither syntax
    # @raise [Nokogiri::XML::SyntaxError] if +xml+ is not well-formed XML
    # @raise [DoctypeError] if +xml+ has a document type declaration
    # @raise [InvalidValueError] if a value is not of its XML data type
    def self.read(xml)
      root = XmlInput.root(xml)
      syntax = SyntaxBinding.for_root(root) or raise UnknownSyntaxError.new(root.name)

      reader = syntax.reader
      document = reader.read(root.document)
      Reading.new(document: document, syntax: syntax, unread: reader.unread)
    end
  end
end
