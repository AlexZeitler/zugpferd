require "bigdecimal"
require_relative "mandatory"
require_relative "code"
require_relative "finding"

module Zugpferd
  module Outgoing
    # The rules an allowance or a charge has, of the document (BG-20, BG-21)
    # and of a line (BG-27, BG-28) alike, for {AllowanceCharge} and
    # {LineAllowanceCharge}, which name their rules and terms: a reason or a
    # reason code (BR-33, BR-38, BR-42, BR-44) of its code list, and an
    # amount that fits its base amount and percentage (PEPPOL-EN16931-R040
    # to R042). The rules of Peppol are fatal for an XRechnung only, so they
    # are findings that {BillingDocument} decides, see {Finding}.
    module AllowanceChargeRules
      # How far the amount may lie from base amount x percentage / 100, the
      # slack of PEPPOL-EN16931-R040 for every currency but HUF, as for the
      # line net amount (see {Line})
      SLACK = BigDecimal("0.02")

      # @param reason [String, nil]
      # @param reason_code [String, nil]
      # @param rules [Array<String>] e.g. ["BR-33", "BR-CO-21"]
      # @param business_term [String] e.g. "BT-97/BT-98"
      # @raise [BusinessRuleError] if neither is given
      def self.check_reason(reason, reason_code, rules, business_term)
        return if Mandatory.given?(reason) || Mandatory.given?(reason_code)

        raise BusinessRuleError.new(rules, business_term, "it has a reason or a reason code, or both")
      end

      # An allowance reason code of UNTDID 5189 (BR-CL-19), a charge reason
      # code of UNTDID 7161 (BR-CL-20)
      #
      # @param reason_code [String, nil]
      # @param charge [Boolean]
      # @param business_term [String] e.g. "BT-98"
      # @raise [BusinessRuleError] if the code is in no list
      def self.check_reason_code(reason_code, charge, business_term)
        if charge
          Code.check(reason_code, "BR-CL-20", business_term, "the charge reason codes of UNTDID 7161")
        else
          Code.check(reason_code, "BR-CL-19", business_term, "the allowance reason codes of UNTDID 5189")
        end
      end

      # As the Schematron of XRechnung checks it: R041 and R042 for one
      # without the other, R040 for an amount off by more than {SLACK}
      #
      # @param amount [BigDecimal]
      # @param base_amount [BigDecimal, nil]
      # @param percentage [BigDecimal, nil]
      # @param terms [Hash] the business terms of +:amount+, +:base_amount+ and +:percentage+
      # @param name [String] "allowance" or "charge", for the requirement
      # @return [Finding, nil] if the base amount and the percentage do not
      #   come together, or the amount is not base amount x percentage / 100
      def self.percentage_finding(amount, base_amount, percentage, terms, name)
        return nil if base_amount.nil? && percentage.nil?

        if percentage.nil?
          return Finding.new(rule: "PEPPOL-EN16931-R042", business_term: terms.fetch(:percentage),
            requirement: "the base amount (#{terms.fetch(:base_amount)}) of the #{name} comes with a percentage")
        end
        if base_amount.nil?
          return Finding.new(rule: "PEPPOL-EN16931-R041", business_term: terms.fetch(:base_amount),
            requirement: "the percentage (#{terms.fetch(:percentage)}) of the #{name} comes with a base amount")
        end

        expected = base_amount * percentage / 100
        return nil if (amount - expected).abs <= SLACK

        Finding.new(rule: "PEPPOL-EN16931-R040", business_term: terms.fetch(:amount),
          requirement: "the amount of the #{name} is base amount x percentage / 100 = " \
            "#{expected.round(4).to_s("F")}, give or take #{SLACK.to_s("F")}",
          value: amount.to_s("F"))
      end
    end
  end
end
