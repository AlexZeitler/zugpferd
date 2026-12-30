require_relative "rule"

module Zugpferd
  module Rules
    # The rules of a price, of a period, and of values that belong together.
    # A rule about a group takes any object with the attributes it names, so
    # that it holds for the {Builder} and for a {Document}.
    module Values
      NET_PRICE = Rule.new(ids: ["BR-27"], business_term: "BT-146", requirement: "a price is 0 or more") do |price|
        price.nil? || !price.negative?
      end

      # The rules of a period, which has +start_date+ and +end_date+
      def self.period_given(id, business_term, requirement)
        Rule.new(ids: [id], business_term: business_term, requirement: requirement) do |period|
          !(period.start_date.nil? && period.end_date.nil?)
        end
      end

      def self.period_order(id, business_term)
        requirement = ->(period) { "the end date is on or after the start date #{period.start_date}" }
        Rule.new(ids: [id], business_term: business_term, requirement: requirement) do |period|
          period.start_date.nil? || period.end_date.nil? || period.end_date >= period.start_date
        end
      end
      private_class_method :period_given, :period_order

      INVOICING_PERIOD = period_given("BR-CO-19", "BG-14", "the invoicing period has a start date, an end date or both")
      INVOICING_PERIOD_ORDER = period_order("BR-29", "BT-74")
      LINE_PERIOD = period_given("BR-CO-20", "BG-26", "the invoice line period has a start date, an end date or both")
      LINE_PERIOD_ORDER = period_order("BR-30", "BT-135")

      # A seller has +identifiers+, +legal_registration_id+ and +vat_identifier+
      SELLER_IDENTIFICATION = Rule.new(
        ids: ["BR-CO-26"], business_term: "BT-29/BT-30/BT-31",
        requirement: "the seller has a seller identifier, a legal registration identifier or a VAT identifier"
      ) do |seller|
        seller.identifiers.any? || !seller.legal_registration_id.nil? || !seller.vat_identifier.nil?
      end

      # A credit transfer has +account_id+, +account_name+ and +payment_service_provider_id+
      PAYMENT_ACCOUNT = Rule.new(
        ids: ["BR-50"], business_term: "BT-84",
        requirement: "a credit transfer (BG-17) has the payment account identifier (BT-84)"
      ) do |transfer|
        !transfer.account_id.nil? || (transfer.account_name.nil? && transfer.payment_service_provider_id.nil?)
      end

      # A payment has +card_account_id+ and +card_holder_name+. BT-87 is
      # mandatory in BG-18 by its cardinality, which has no rule number
      PAYMENT_CARD = Rule.new(
        ids: [], business_term: "BT-88",
        requirement: "the payment card information (BG-18) has the primary account number (BT-87)"
      ) do |payment|
        !payment.card_account_id.nil? || payment.card_holder_name.nil?
      end

      # The period of a line and the invoicing period of its document
      LinePeriods = Data.define(:line, :invoicing)

      # A rule of Peppol, which XRechnung has as well; EN 16931 has none
      LINE_PERIOD_START = Rule.new(
        ids: ["PEPPOL-EN16931-R110"], business_term: "BT-134",
        requirement: ->(periods) { "the line period starts on or after the invoicing period, #{periods.invoicing.start_date}" }
      ) do |periods|
        line_start = periods.line&.start_date
        invoicing_start = periods.invoicing&.start_date
        line_start.nil? || invoicing_start.nil? || line_start >= invoicing_start
      end

      # The rules a document can be asked about as it is; the others are about
      # what a caller gives the {Builder}
      OF_A_DOCUMENT = [NET_PRICE, INVOICING_PERIOD_ORDER, LINE_PERIOD_ORDER, SELLER_IDENTIFICATION, LINE_PERIOD_START].freeze

      # The net amount of a line and the unrounded amount it follows from
      LineAmounts = Data.define(:net_amount, :expected)

      # How far a line net amount may lie from quantity x price + charges -
      # allowances, for every currency but HUF
      LINE_NET_SLACK = BigDecimal("0.02")

      # A rule of Peppol, which XRechnung has as well; EN 16931 has none
      LINE_NET_AMOUNT = Rule.new(
        ids: ["PEPPOL-EN16931-R120"], business_term: "BT-131",
        requirement: lambda { |amounts|
          "the line net amount is quantity x net price / base quantity + charges - allowances = " \
            "#{amounts.expected.round(4).to_s("F")}, give or take #{LINE_NET_SLACK.to_s("F")}"
        }
      ) do |amounts|
        (amounts.net_amount - amounts.expected).abs <= LINE_NET_SLACK
      end
    end
  end
end
