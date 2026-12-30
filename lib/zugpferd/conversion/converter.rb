require_relative "../reader"
require_relative "document_adapter"
require_relative "check"
require_relative "../syntax/ubl"
require_relative "../syntax/cii"
require_relative "../syntax_binding"
require_relative "../specification"

module Zugpferd
  module Conversion
    # The result of a conversion: the XML in the target syntax, and what
    # the CEN Schematron of that syntax will reject in it
    #
    # @!attribute [r] xml
    #   @return [String]
    # @!attribute [r] findings
    #   @return [Array<InvalidValueError>] the rules it breaks, of those {Check} knows
    # @!attribute [r] unread
    #   @return [Array<Reader::Unread>] what the source holds and +xml+ does not
    Result = Data.define(:xml, :findings, :unread)

    # Converts someone else's invoice into a target syntax: reads it with
    # the reader of its syntax, which keeps what the document holds, and
    # writes it with the serializer of the target, which checks nothing.
    # What the target's Schematron will reject is reported, not refused, see
    # {Check}. A {Model} never goes into a serializer: {DocumentAdapter}
    # hands it over.
    #
    # The source syntax follows from the root element, see
    # {SyntaxBinding.for_root}, so the converter is named after the target
    # only, see {UBL::Converter} and {CII::Converter}.
    class Converter
      # @param target [SyntaxBinding] the syntax to convert into
      def initialize(target)
        @target = target
      end

      # @param xml [String, IO, Pathname, Nokogiri::XML::Document] UBL or CII XML, see {XmlInput}
      # @return [Result]
      # @raise [UnknownSyntaxError] if the root element is of neither syntax
      # @raise [Nokogiri::XML::SyntaxError, DoctypeError, InvalidValueError] as {Reader.read}
      # @raise [UnwritableValueError] if the target syntax has no place for
      #   a value, e.g. a ZUGFeRD invoice in UBL, which ZUGFeRD does not have
      def convert(xml)
        reading = Reader.read(xml)
        check_specification(reading.document.customization_id)
        document = DocumentAdapter.document(reading.document)
        Result.new(xml: @target.serializer.serialize(document), findings: Check.findings(document, @target),
          unread: reading.unread)
      end

      private

      # E.g. ZUGFeRD and Factur-X, which exist in CII only
      def check_specification(customization_id)
        specification = Specification.for(customization_id)
        return if specification.nil? || specification.exists_in?(@target)

        raise UnwritableValueError.new("BT-24", syntax: @target,
          limit: "#{specification} exists in #{specification.syntaxes.join(" and ")} only",
          ways_out: ["write #{specification.syntaxes.map(&:name).join(" or ")}"])
      end
    end
  end

  module UBL
    # Converts a CII or UBL invoice into UBL, see {Conversion::Converter}
    #
    # @example
    #   result = Zugpferd::UBL::Converter.new.convert(cii_xml)
    #   result.xml       # => "<?xml ...><Invoice ..."
    #   result.findings  # => what the UBL Schematron of EN 16931 will reject
    class Converter < Conversion::Converter
      def initialize
        super(SyntaxBinding::UBL_2_1)
      end
    end
  end

  module CII
    # Converts a UBL or CII invoice into CII, see {Conversion::Converter}
    class Converter < Conversion::Converter
      def initialize
        super(SyntaxBinding::CII_D16B)
      end
    end
  end
end
