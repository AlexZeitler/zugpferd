require_relative "checked_copy"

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

      def initialize(id:, description: nil, external_uri: nil, content: nil, mime_code: nil, filename: nil)
        super
      end

      # @return [Model::AdditionalDocument]
      def to_additional_document
        Model::AdditionalDocument.new(id: id, description: description, external_uri: external_uri,
          content: content, mime_code: mime_code, filename: filename)
      end
    end
  end
end
