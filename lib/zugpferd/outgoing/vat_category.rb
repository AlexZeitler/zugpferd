require_relative "../model/decimal"
require_relative "checked_copy"
require_relative "code"

module Zugpferd
  module Outgoing
    VatCategory = Data.define(:code, :rate, :exemption_reason, :exemption_reason_code)

    # A VAT category with its rate and exemption reason, as one value.
    #
    # Why it exists: the code, the rate and the exemption reason decide
    # together whether the VAT is right. S has a rate above 0, E has a rate
    # of 0 and an exemption reason, O has no rate at all. As loose attributes
    # at the line, the allowance and the VAT breakdown, nothing ties them.
    #
    # Benefit: the one place of the rules of each category (x-05 to x-07 and
    # x-10 of S, Z, E, AE, K, G, O, L and M). A line, an allowance or a
    # charge takes a VatCategory, and {BillingDocument} derives the VAT breakdown
    # from them, with the exemption reason given here.
    #
    # It is a Data class (see {CheckedCopy}): two categories with the same values
    # are equal, and it has +to_h+, +with+ and pattern matching. +with+
    # checks the rules again.
    #
    # B (split payment) is refused: BR-B-01 allows it in domestic Italian
    # invoices only, which {Outgoing} does not support.
    #
    # @example
    #   VatCategory.standard(19)
    #   VatCategory.exempt(reason_code: "VATEX-EU-132")
    #   VatCategory.not_subject(reason: "Not subject to VAT")
    #   VatCategory.new(code: "S", rate: 19)   # the same as VatCategory.standard(19)
    #
    # @!attribute [r] code
    #   @return [String] BT-151/BT-95/BT-102/BT-118 VAT category code
    # @!attribute [r] rate
    #   @return [BigDecimal, nil] BT-152/BT-96/BT-103/BT-119 VAT rate in percent
    # @!attribute [r] exemption_reason
    #   @return [String, nil] BT-120 VAT exemption reason text
    # @!attribute [r] exemption_reason_code
    #   @return [String, nil] BT-121 VAT exemption reason code
    class VatCategory
      include CheckedCopy

      # What each category requires of its rate and its exemption reason, of
      # the identifiers of seller and buyer (x-02 to x-04, checked by
      # {BillingDocument}, which sees the parties), and the prefix of its
      # rules. The identifiers as the Schematrons test them: for S, Z, E, AE,
      # L and M the seller's VAT identifier (BT-31) or tax registration
      # identifier (BT-32), schemeID VA or FC in CII; for K and G the VAT
      # identifier only, schemeID VA. The VAT identifier of the seller tax
      # representative (BT-63) stands in for the seller's
      RULES = {
        "S" => {rate: :positive, exemption_reason: :forbidden, seller: :vat_or_tax_registration, rule_prefix: "BR-S"},
        "Z" => {rate: :zero, exemption_reason: :forbidden, seller: :vat_or_tax_registration, rule_prefix: "BR-Z"},
        "E" => {rate: :zero, exemption_reason: :required, seller: :vat_or_tax_registration, rule_prefix: "BR-E"},
        "AE" => {rate: :zero, exemption_reason: :required, seller: :vat_or_tax_registration,
                 buyer: :vat_or_legal_registration, rule_prefix: "BR-AE"},
        "K" => {rate: :zero, exemption_reason: :required, seller: :vat, buyer: :vat, rule_prefix: "BR-IC"},
        "G" => {rate: :zero, exemption_reason: :required, seller: :vat, rule_prefix: "BR-G"},
        "O" => {rate: :none, exemption_reason: :required, seller: :no_vat, buyer: :no_vat, rule_prefix: "BR-O"},
        # BR-AF-05 to BR-AF-07 allow a rate of 0, and so does the UBL
        # Schematron (>= 0); the CII Schematron checks > 0. Above 0 passes both
        "L" => {rate: :positive, exemption_reason: :forbidden, seller: :vat_or_tax_registration, rule_prefix: "BR-AF"},
        "M" => {rate: :zero_or_positive, exemption_reason: :forbidden, seller: :vat_or_tax_registration,
                rule_prefix: "BR-AG"}
      }.freeze

      # What a rate requirement means in a message
      RATE_REQUIREMENTS = {
        positive: "a rate above 0", zero: "a rate of 0",
        zero_or_positive: "a rate of 0 or more", none: "no rate"
      }.freeze

      # S, standard rated
      # @param rate [BigDecimal, Integer, String] above 0
      def self.standard(rate)
        new(code: "S", rate: rate)
      end

      # Z, zero rated goods
      def self.zero_rated
        new(code: "Z", rate: 0)
      end

      # E, exempt from VAT
      # @param reason [String, nil] BT-120
      # @param reason_code [String, nil] BT-121, e.g. "VATEX-EU-132"
      def self.exempt(reason: nil, reason_code: nil)
        new(code: "E", rate: 0, exemption_reason: reason, exemption_reason_code: reason_code)
      end

      # AE, VAT reverse charge
      # @param reason [String, nil] BT-120
      # @param reason_code [String, nil] BT-121, e.g. "VATEX-EU-AE"
      def self.reverse_charge(reason: nil, reason_code: nil)
        new(code: "AE", rate: 0, exemption_reason: reason, exemption_reason_code: reason_code)
      end

      # K, VAT exempt for EEA intra-community supply of goods and services
      # @param reason [String, nil] BT-120
      # @param reason_code [String, nil] BT-121, e.g. "VATEX-EU-IC"
      def self.intra_community(reason: nil, reason_code: nil)
        new(code: "K", rate: 0, exemption_reason: reason, exemption_reason_code: reason_code)
      end

      # G, free export item, VAT not charged
      # @param reason [String, nil] BT-120
      # @param reason_code [String, nil] BT-121, e.g. "VATEX-EU-G"
      def self.export(reason: nil, reason_code: nil)
        new(code: "G", rate: 0, exemption_reason: reason, exemption_reason_code: reason_code)
      end

      # O, services outside scope of tax
      # @param reason [String, nil] BT-120
      # @param reason_code [String, nil] BT-121, e.g. "VATEX-EU-O"
      def self.not_subject(reason: nil, reason_code: nil)
        new(code: "O", exemption_reason: reason, exemption_reason_code: reason_code)
      end

      # L, Canary Islands general indirect tax (IGIC)
      # @param rate [BigDecimal, Integer, String] above 0
      def self.canary_islands(rate)
        new(code: "L", rate: rate)
      end

      # M, tax for production, services and importation in Ceuta and Melilla (IPSI)
      # @param rate [BigDecimal, Integer, String] 0 or more
      def self.ceuta_and_melilla(rate)
        new(code: "M", rate: rate)
      end

      # @param code [String] a key of {RULES}
      # @param rate [BigDecimal, Integer, Float, String, nil] the rate in percent
      # @param exemption_reason [String, nil] BT-120
      # @param exemption_reason_code [String, nil] BT-121
      # @raise [BusinessRuleError] if the code is B (BR-B-01) or unknown, or
      #   if the rate or the exemption reason does not fit the code
      def initialize(code:, rate: nil, exemption_reason: nil, exemption_reason_code: nil)
        super(code: code, rate: Model::Decimal.coerce(:rate, rate),
              exemption_reason: exemption_reason, exemption_reason_code: exemption_reason_code)
        check_rules
      end

      # @return [String] the prefix of the rules of the category, e.g. "BR-IC" for K
      def rule_prefix
        RULES.fetch(code)[:rule_prefix]
      end

      # @return [Symbol] what the category requires of the seller's
      #   identifiers, see {RULES}
      def seller_requirement
        RULES.fetch(code)[:seller]
      end

      # @return [Symbol, nil] what the category requires of the buyer's
      #   identifiers, see {RULES}; nil for none
      def buyer_requirement
        RULES.fetch(code)[:buyer]
      end

      private

      def check_rules
        if code == "B"
          raise BusinessRuleError.new(["BR-B-01"], "BT-151/BT-95/BT-102",
            "VAT category B (split payment) is for domestic Italian invoices only, " \
            "which Zugpferd::Outgoing does not support", code)
        end
        rules = RULES[code]
        unless rules
          raise BusinessRuleError.new(%w[BR-CL-17 BR-CL-18], "BT-151/BT-95/BT-102/BT-118",
            "a VAT category is one of #{RULES.keys.join(", ")}", code.to_s)
        end

        check_rate(rules[:rate], rules[:rule_prefix])
        check_exemption_reason(rules[:exemption_reason], rules[:rule_prefix])
        Code.check(exemption_reason_code, "BR-CL-22", "BT-121", "the VAT exemption reason codes (VATEX)")
      end

      def check_rate(requirement, rule_prefix)
        return if rate_fits?(requirement)

        raise BusinessRuleError.new(%w[05 06 07].map { |number| "#{rule_prefix}-#{number}" },
          "BT-152/BT-96/BT-103",
          "VAT category #{code} has #{RATE_REQUIREMENTS.fetch(requirement)}",
          rate&.to_s("F"))
      end

      def rate_fits?(requirement)
        case requirement
        when :positive then !rate.nil? && rate.positive?
        when :zero then !rate.nil? && rate.zero?
        when :zero_or_positive then !rate.nil? && !rate.negative?
        when :none then rate.nil?
        end
      end

      def check_exemption_reason(requirement, rule_prefix)
        given = !exemption_reason.nil? || !exemption_reason_code.nil?
        return if given == (requirement == :required)

        raise BusinessRuleError.new(["#{rule_prefix}-10"], "BT-120/BT-121",
          "VAT category #{code} has #{given ? "no" : "an"} exemption reason")
      end
    end
  end
end
