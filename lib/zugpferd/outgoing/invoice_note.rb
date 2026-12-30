require_relative "checked_copy"
require_relative "code"

module Zugpferd
  module Outgoing
    InvoiceNote = Data.define(:content, :subject_code)

    # An invoice note (BG-1) of an outgoing document. A document has any
    # number of them.
    #
    # It exists apart from {Model::InvoiceNote} so that {Outgoing} uses no
    # class of {Model}, and so that a note without text is refused where it
    # is given: the note (BT-22) is mandatory in BG-1.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] content
    #   @return [String] BT-22 invoice note
    # @!attribute [r] subject_code
    #   @return [String, nil] BT-21 invoice note subject code (UNTDID 4451)
    class InvoiceNote
      include CheckedCopy

      # BT-22 is mandatory in BG-1 by its cardinality, which has no rule number
      #
      # @raise [BusinessRuleError] if the note has no text
      def initialize(content:, subject_code: nil)
        if content.nil? || content.to_s.strip.empty?
          raise BusinessRuleError.new([], "BT-22", "an invoice note (BG-1) has its text")
        end
        Code.check(subject_code, "BR-CL-08", "BT-21", "the subject codes of UNTDID 4451")

        super
      end

      # @return [Model::InvoiceNote]
      def to_invoice_note
        Model::InvoiceNote.new(content: content, subject_code: subject_code)
      end
    end
  end
end
