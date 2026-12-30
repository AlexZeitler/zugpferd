require_relative "rule"

module Zugpferd
  module Rules
    CategoryAmount = Data.define(:given, :derived, :zero_rated, :label)

    # The VAT amount of a category (BT-117), as given and as it follows from
    # the taxable amount and the rate.
    #
    # @!attribute [r] given
    #   @return [BigDecimal]
    # @!attribute [r] derived
    #   @return [BigDecimal] the taxable amount times the rate, rounded
    # @!attribute [r] zero_rated
    #   @return [Boolean] whether the category has a rate of 0 or none
    # @!attribute [r] label
    #   @return [String] the category for the message, e.g. "S at 19 %"
    class CategoryAmount
      # How far the two may lie apart: less than this in UBL, at most this in CII
      SLACK = BigDecimal(1)

      # At a rate of 0 the Schematrons round the amount and take up to 0.49.
      # The rule takes 0 only: there is no VAT to round
      RULE = Rule.new(ids: ["BR-CO-17"], business_term: "BT-117",
        requirement: lambda { |amount|
          next "the VAT amount of category #{amount.label} is 0" if amount.zero_rated

          "the VAT amount of category #{amount.label} lies less than #{SLACK.to_s("F")} (in CII at most) from the " \
            "taxable amount times the rate, #{amount.derived.to_s("F")}"
        },
        conditions: [
          Condition.new(syntaxes: [SyntaxBinding::UBL_2_1]) { |amount| amount.zero_rated ? amount.given.zero? : amount.distance < SLACK },
          Condition.new(syntaxes: [SyntaxBinding::CII_D16B]) { |amount| amount.zero_rated ? amount.given.zero? : amount.distance <= SLACK }
        ])

      # @return [BigDecimal] how far the two lie apart
      def distance
        (given - derived).abs
      end
    end
  end
end
