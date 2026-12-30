require "nokogiri"
require_relative "syntax_adapter"
require_relative "check"
require_relative "../syntax/ubl"
require_relative "../syntax/cii"
require_relative "../syntax_binding"

module Zugpferd
  module Conversion
    # The result of a conversion: the XML in the target syntax, and what
    # the CEN Schematron of that syntax will reject in it
    #
    # @!attribute [r] xml
    #   @return [String]
    # @!attribute [r] findings
    #   @return [Array<InvalidValueError>] empty if there is nothing to reject
    Result = Data.define(:xml, :findings)

    # Converts someone else's invoice into a target syntax: reads it with
    # the reader of its syntax, which keeps what the document holds, and
    # writes it with the serializer of the target, which checks nothing.
    # What the target's Schematron will reject is reported, not refused, see
    # {Check}. A {Model} never goes into a serializer: {SyntaxAdapter}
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

      # @param xml [String] UBL or CII XML
      # @return [Result]
      # @raise [ArgumentError] if the root element is of neither syntax
      # @raise [UnwritableValueError] if the target syntax has no place for
      #   a value, e.g. a ZUGFeRD invoice in UBL, which ZUGFeRD does not have
      def convert(xml)
        model = source(xml).reader.new.read(xml)
        check_specification(model.customization_id)
        document = SyntaxAdapter.document(model)
        Result.new(xml: @target.serializer.serialize(document), findings: Check.findings(document, @target))
      end

      private

      def source(xml)
        root = Nokogiri::XML(xml).root
        SyntaxBinding.for_root(root&.namespace&.href, root&.name) or
          raise ArgumentError, "Neither UBL nor CII: the root element is #{root&.name.inspect}"
      end

      # ZUGFeRD and Factur-X exist in CII only
      def check_specification(customization_id)
        return unless @target.equal?(SyntaxBinding::UBL) && customization_id.to_s.include?("urn:factur-x.eu")

        raise UnwritableValueError.new("BT-24", syntax: @target,
          limit: "ZUGFeRD and Factur-X exist in CII only, and the document is #{customization_id}",
          ways_out: ["write CII"])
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
        super(SyntaxBinding::UBL)
      end
    end
  end

  module CII
    # Converts a UBL or CII invoice into CII, see {Conversion::Converter}
    class Converter < Conversion::Converter
      def initialize
        super(SyntaxBinding::CII)
      end
    end
  end
end
