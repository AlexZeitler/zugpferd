require_relative "serializable"

module Zugpferd
  module Model
    # Invoice note (BG-1). A document has any number of them.
    #
    # @example
    #   InvoiceNote.new(content: "Thank you for your order", subject_code: "AAI")
    class InvoiceNote
      include Serializable

      # @return [String] BT-22 Invoice note
      # @return [String, nil] BT-21 Invoice note subject code (UNTDID 4451)
      attr_accessor :content, :subject_code

      # @param content [String] BT-22 Invoice note
      # @param subject_code [String, nil] BT-21 Invoice note subject code
      def initialize(content:, subject_code: nil)
        @content = content
        @subject_code = subject_code
      end
    end
  end
end
