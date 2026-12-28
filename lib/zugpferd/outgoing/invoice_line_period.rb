require_relative "checked_copy"

module Zugpferd
  module Outgoing
    InvoiceLinePeriod = Data.define(:start_date, :end_date)

    # The invoice line period (BG-26) of a line of an outgoing document: a
    # start date, an end date or both (BR-CO-20), the end not before the
    # start (BR-30).
    #
    # Why it exists: two dates on their own can end before they start, and
    # the recipient's validator rejects the invoice. A class apart from
    # {InvoicingPeriod}, which has the same rules for the document, so that
    # an error names the one rule of the period it is about.
    #
    # Benefit: the one place of the rules of the line period.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] start_date
    #   @return [Date, nil] BT-134 invoice line period start date
    # @!attribute [r] end_date
    #   @return [Date, nil] BT-135 invoice line period end date
    class InvoiceLinePeriod
      include CheckedCopy

      # @param start_date [Date, nil]
      # @param end_date [Date, nil]
      # @raise [BusinessRuleError] if both dates are missing (BR-CO-20), or
      #   if the end date is before the start date (BR-30)
      def initialize(start_date: nil, end_date: nil)
        super
        check_rules
      end

      private

      def check_rules
        if start_date.nil? && end_date.nil?
          raise BusinessRuleError.new(["BR-CO-20"], "BG-26",
            "the invoice line period has a start date, an end date or both")
        end
        return if start_date.nil? || end_date.nil? || end_date >= start_date

        raise BusinessRuleError.new(["BR-30"], "BT-135",
          "the end date is on or after the start date #{start_date}", end_date.to_s)
      end
    end
  end
end
