module Zugpferd
  module Model
    # An additional supporting document (BG-24).
    #
    # @example Embedded PDF attachment
    #   Zugpferd::Model::AdditionalDocument.new(
    #     id: "TIMESHEET-001",
    #     description: "Timesheet January 2026",
    #     content: File.binread("timesheet.pdf"),
    #     mime_code: "application/pdf",
    #     filename: "timesheet.pdf",
    #   )
    class AdditionalDocument
      # @return [String] BT-122 Supporting document reference
      # @return [String, nil] BT-123 Supporting document description
      # @return [String, nil] BT-124 External document location (URI)
      # @return [String, nil] BT-125 Attached document (raw binary content)
      # @return [String, nil] BT-125-1 Attached document MIME code
      # @return [String, nil] BT-125-2 Attached document filename
      attr_accessor :id, :description, :external_uri, :content, :mime_code, :filename

      # @param id [String] BT-122 Supporting document reference
      # @param rest [Hash] additional attributes set via accessors
      def initialize(id:, **rest)
        @id = id
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
