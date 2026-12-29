require_relative "serializable"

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
      include Serializable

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

      # Like {Serializable#as_json}, with the attached document (BT-125) in
      # Base64, as in the XML: JSON has no binary type. Its content is bytes
      # whatever the encoding of the String, also for a text file assigned
      # with +File.read+.
      #
      # @return [Hash{String => Object}]
      def as_json(*)
        super.merge("content" => content && [content].pack("m0"))
      end
    end
  end
end
