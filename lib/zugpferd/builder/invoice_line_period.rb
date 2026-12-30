require_relative "../rules/values"
require_relative "checked_copy"
require_relative "rule_check"

module Zugpferd
  module Builder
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
        RuleCheck.check(Rules::Values::LINE_PERIOD, self)
        RuleCheck.check(Rules::Values::LINE_PERIOD_ORDER, self, shown: end_date)
      end
    end
  end
end
