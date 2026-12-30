require_relative "../model/decimal"
require_relative "../rules/vat_category"
require_relative "checked_copy"
require_relative "rule_check"

module Zugpferd
  module Builder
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
    # invoices only, which {Builder} does not support.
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

      # @param code [String] a code of {Rules::VatCategory::ALL}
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

      # @return [Rules::VatCategory] the rules of the code
      def rules
        Rules::VatCategory.for(code)
      end

      private

      def check_rules
        if code == "B"
          raise BusinessRuleError.new(["BR-B-01"], "BT-151/BT-95/BT-102",
            "VAT category B (split payment) is for domestic Italian invoices only, " \
            "which Zugpferd::Builder does not support", code)
        end
        unless rules
          raise BusinessRuleError.new(%w[BR-CL-17 BR-CL-18], "BT-151/BT-95/BT-102/BT-118",
            "a VAT category is one of #{Rules::VatCategory::ALL.map(&:code).join(", ")}", code.to_s)
        end

        RuleCheck.check(rules.rate_rule(*Rules::VatCategory::PLACES), rate)
        RuleCheck.check(rules.exemption_rule, self, shown: nil)
      end
    end
  end
end
