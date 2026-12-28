require_relative "checked_copy"

module Zugpferd
  module Outgoing
    PrecedingInvoice = Data.define(:number, :issue_date)

    # A reference to a preceding invoice (BG-3) of an outgoing document,
    # e.g. the invoice a credit note corrects.
    #
    # It exists apart from {Model::PrecedingInvoice} so that {Outgoing}
    # uses no class of {Model}: as a Data class it is frozen and compared by
    # its values, so two documents with the same references are equal.
    #
    # @!attribute [r] number
    #   @return [String] BT-25 preceding invoice number
    # @!attribute [r] issue_date
    #   @return [Date, nil] BT-26 preceding invoice issue date
    class PrecedingInvoice
      include CheckedCopy

      def initialize(number:, issue_date: nil)
        super
      end

      # @return [Model::PrecedingInvoice]
      def to_preceding_invoice
        Model::PrecedingInvoice.new(number: number, issue_date: issue_date)
      end
    end
  end
end
