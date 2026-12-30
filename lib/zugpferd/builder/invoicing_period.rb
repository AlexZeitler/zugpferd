require_relative "../rules/values"
require_relative "checked_copy"
require_relative "rule_check"

module Zugpferd
  module Builder
    InvoicingPeriod = Data.define(:start_date, :end_date)

    # The invoicing period (BG-14) of an outgoing document: a start date, an
    # end date or both (BR-CO-19), the end not before the start (BR-29).
    #
    # Why it exists: two dates on their own can end before they start, and
    # the recipient's validator rejects the invoice. A class apart from
    # {InvoiceLinePeriod}, which has the same rules for the line, so that an
    # error names the one rule of the period it is about.
    #
    # Benefit: the one place of the rules of the invoicing period.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] start_date
    #   @return [Date, nil] BT-73 invoicing period start date
    # @!attribute [r] end_date
    #   @return [Date, nil] BT-74 invoicing period end date
    class InvoicingPeriod
      include CheckedCopy

      # @param start_date [Date, nil]
      # @param end_date [Date, nil]
      # @raise [BusinessRuleError] if both dates are missing (BR-CO-19), or
      #   if the end date is before the start date (BR-29)
      def initialize(start_date: nil, end_date: nil)
        super
        RuleCheck.check(Rules::Values::INVOICING_PERIOD, self)
        RuleCheck.check(Rules::Values::INVOICING_PERIOD_ORDER, self, shown: end_date)
      end
    end
  end
end
