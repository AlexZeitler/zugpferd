require_relative "checked_copy"
require_relative "mandatory"
require_relative "code"

module Zugpferd
  module Outgoing
    AdditionalDocument = Data.define(:id, :description, :external_uri, :content, :mime_code, :filename)

    # An additional supporting document (BG-24) of an outgoing document,
    # e.g. a timesheet as an attached PDF.
    #
    # It exists apart from {Model::AdditionalDocument} so that {Outgoing}
    # uses no class of {Model}: as a Data class it is frozen and compared by
    # its values, so two documents with the same attachments are equal.
    #
    # @example
    #   Zugpferd::Outgoing::AdditionalDocument.new(
    #     id: "TIMESHEET-001", description: "Timesheet January 2026",
    #     content: File.binread("timesheet.pdf"), mime_code: "application/pdf", filename: "timesheet.pdf"
    #   )
    #
    # @!attribute [r] id
    #   @return [String] BT-122 supporting document reference
    # @!attribute [r] description
    #   @return [String, nil] BT-123 supporting document description
    # @!attribute [r] external_uri
    #   @return [String, nil] BT-124 external document location
    # @!attribute [r] content
    #   @return [String, nil] BT-125 attached document, its raw bytes
    # @!attribute [r] mime_code
    #   @return [String, nil] BT-125-1 attached document MIME code
    # @!attribute [r] filename
    #   @return [String, nil] BT-125-2 attached document filename
    class AdditionalDocument
      include CheckedCopy

      # @raise [BusinessRuleError] if the reference is missing (BR-52)
      def initialize(id:, description: nil, external_uri: nil, content: nil, mime_code: nil, filename: nil)
        Mandatory.check(id, "BR-52", "BT-122", "the supporting document has a reference")
        super
      end

      # @return [Array<Finding>] the code list rules whose level depends on
      #   the specification identifier (BT-24), see {Finding}: the MIME code
      #   (BR-CL-24), which the XRechnung extension takes from its own list
      #   (BR-DEX-01)
      def findings
        found = Code.finding(mime_code, "BR-CL-24", "BT-125-1", "the MIME codes EN 16931 allows")
        found ? [found.with(requirement: "supporting document #{id}: #{found.requirement}")] : []
      end

      # @return [Model::AdditionalDocument]
      def to_additional_document
        Model::AdditionalDocument.new(id: id, description: description, external_uri: external_uri,
          content: content, mime_code: mime_code, filename: filename)
      end
    end
  end
end
