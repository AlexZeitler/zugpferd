require_relative "rule"

module Zugpferd
  module Rules
    CategoryAmount = Data.define(:tax_amount, :taxable_amount, :rate)

    # The VAT amount of a category (BT-117) and what it follows from, as
    # BR-CO-17 tests them.
    #
    # @!attribute [r] tax_amount
    #   @return [BigDecimal, nil] BT-117
    # @!attribute [r] taxable_amount
    #   @return [BigDecimal, nil] BT-116
    # @!attribute [r] rate
    #   @return [BigDecimal, nil] BT-119
    class CategoryAmount
      # How far the amount may lie from the taxable amount times the rate:
      # less than this in UBL, at most this in CII
      SLACK = BigDecimal(1)

      # At a rate that rounds to 0, or without one, the amount rounds to 0
      RULE = Rule.new(
        ids: ["BR-CO-17"], business_term: "BT-117",
        requirement: lambda { |amount|
          next "the VAT amount at a rate of 0 rounds to 0" if amount.zero_rated?

          "the VAT amount lies less than #{SLACK.to_s("F")}, in CII at most, from the taxable amount times the rate, " \
            "#{amount.derived.to_s("F")}"
        },
        conditions: [
          Condition.new(syntaxes: [SyntaxBinding::UBL_2_1]) { |amount| amount.fits? { |distance| distance < SLACK } },
          Condition.new(syntaxes: [SyntaxBinding::CII_D16B]) { |amount| amount.fits? { |distance| distance <= SLACK } }
        ]
      )

      # As XPath rounds: a half goes up, also for a negative number
      def self.round(number, decimals = 0)
        factor = 10**decimals
        BigDecimal((number * factor + BigDecimal("0.5")).floor) / factor
      end

      # @return [Boolean]
      def zero_rated?
        rate.nil? || self.class.round(rate).zero?
      end

      # @return [BigDecimal] the taxable amount times the rate, rounded; the
      #   rule compares the amounts without their sign
      def derived
        self.class.round(taxable_amount.abs * rate / 100, 2)
      end

      # Whether a missing amount is there is the business of BR-45 and BR-46
      #
      # @yieldparam distance [BigDecimal] how far the amount lies from {#derived}
      # @return [Boolean]
      def fits?
        return true if tax_amount.nil? || (taxable_amount.nil? && !zero_rated?)
        return self.class.round(tax_amount).zero? if zero_rated?

        yield((tax_amount.abs - derived).abs)
      end
    end
  end
end
