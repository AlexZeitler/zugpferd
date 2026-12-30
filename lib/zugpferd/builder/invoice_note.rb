require_relative "../rules/mandatory"
require_relative "checked_copy"
require_relative "rule_check"

module Zugpferd
  module Builder
    InvoiceNote = Data.define(:content, :subject_code)

    # An invoice note (BG-1) of an outgoing document. A document has any
    # number of them.
    #
    # It exists apart from {Model::InvoiceNote} so that {Builder} uses no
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
        RuleCheck.check(Rules::Mandatory::NOTE, content)
        super
      end

      # @return [Model::InvoiceNote]
      def to_invoice_note
        Model::InvoiceNote.new(content: content, subject_code: subject_code)
      end
    end
  end
end
