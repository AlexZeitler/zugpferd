require "bigdecimal"
require_relative "mandatory"
require_relative "finding"
require_relative "../specification"

module Zugpferd
  module Outgoing
    # The rules of EN 16931, and of Peppol as XRechnung applies them, that
    # need several values of a {BillingDocument}, e.g. its VAT categories and
    # its parties together. What {Outgoing} guarantees, see {BillingDocument}.
    # Each is written as the UBL and the CII Schematron test it.
    #
    # A rule of EN 16931 raises {BusinessRuleError} where the document is
    # created. A rule whose level depends on the specification identifier
    # (BT-24) is a {Finding}, of the document or of one of its values, and
    # {Specification} decides it by the document's identifier: a fatal one
    # raises there as well, the others are {BillingDocument#warnings}.
    module DocumentRules
      # The rule suffix of the identifier rules (x-02 to x-04) and of the
      # rules of O (BR-O-12 to BR-O-14), by where a VAT category is given
      ENTRY_RULES = {line: %w[02 12], allowance: %w[03 13], charge: %w[04 14]}.freeze

      private

      # O alone comes before the identifiers: mixed with another category,
      # O is the mistake, not the identifiers the other one requires
      def check_document_rules
        check_payee
        check_not_subject_to_vat_alone
        check_vat_identifiers
        check_intra_community_supply
        check_amount_due
        check_vat_accounting_currency
        check_specification_findings
      end

      # Raises the first finding that is fatal for the specification
      # identifier, see {#specification_findings}
      def check_specification_findings
        fatal = specification_findings.find { |finding| finding.level == :fatal }
        raise fatal.to_error if fatal
      end

      # The findings of the document and of its values, each decided by the
      # specification identifier (BT-24): with its level, and for a code
      # with the rule the validator of that identifier checks it with, see
      # {Specification.code_finding}. A code that rule takes is no finding
      #
      # @return [Array<Finding>]
      def specification_findings
        values = lines + allowance_charges + [seller, buyer, payee, payment_instructions].compact + additional_documents
        (document_findings + values.flat_map(&:findings)).filter_map { |finding| decide(finding) }
      end

      def decide(finding)
        rule, level = if finding.rule.start_with?("BR-CL-")
          Specification.code_finding(specification_identifier, finding.value, finding.rule, CodeList::LISTS.keys)
        else
          [finding.rule, Specification.level(specification_identifier, finding.rule)]
        end
        finding.with(rule: rule, level: level) if rule
      end

      # The rules of Peppol that need several values of the document
      def document_findings
        [vat_accounting_currency_finding].compact + line_period_findings
      end

      # The VAT category of each line, allowance and charge, with where it is
      # given, see ENTRY_RULES
      def vat_category_entries
        lines.map { |line| [:line, line.vat_category] } +
          allowance_charges.map { |entry| [entry.charge ? :charge : :allowance, entry.vat_category] }
      end

      # BR-17: the payee differs from the seller. The UBL Schematron compares
      # the payee name with the seller's trading name (cac:PartyName) and the
      # identifiers, the CII one with the seller name, the identifiers and
      # the legal registration identifier
      def check_payee
        return unless payee

        same = [seller.name, seller.trading_name].include?(payee.name) ||
          seller.identifiers.map(&:value).include?(payee.identifier&.value) ||
          (payee.legal_registration_id && payee.legal_registration_id.value == seller.legal_registration_id&.value)
        return unless same

        raise BusinessRuleError.new(["BR-17"], "BG-10",
          "the payee differs from the seller, in its name, identifier and legal registration identifier; " \
          "without a payee, the seller is paid")
      end

      # x-02 to x-04 of each VAT category, see VatCategory::RULES. They name
      # the rule of where the category is given: x-02 for a line, x-03 for
      # an allowance, x-04 for a charge
      def check_vat_identifiers
        vat_category_entries.group_by { |_place, vat_category| vat_category.code }.each do |code, entries|
          vat_category = entries.first.last
          rules = entries.map { |place, _vat_category| "#{vat_category.rule_prefix}-#{ENTRY_RULES.fetch(place).first}" }.uniq
          check_seller_identifiers(code, vat_category.seller_requirement, rules)
          check_buyer_identifiers(code, vat_category.buyer_requirement, rules)
        end
      end

      def check_seller_identifiers(code, requirement, rules)
        seller_vat = Mandatory.given?(seller.vat_identifier) || Mandatory.given?(seller_tax_representative&.vat_identifier)
        case requirement
        when :vat_or_tax_registration
          return if seller_vat || Mandatory.given?(seller.tax_registration_identifier)

          raise BusinessRuleError.new(rules, "BT-31/BT-32/BT-63",
            "VAT category #{code} needs the seller's VAT identifier or tax registration identifier, " \
            "or the VAT identifier of the seller tax representative")
        when :vat
          return if seller_vat

          raise BusinessRuleError.new(rules, "BT-31/BT-63",
            "VAT category #{code} needs the seller's VAT identifier or the VAT identifier of the seller tax representative")
        when :no_vat
          return unless seller_vat

          raise BusinessRuleError.new(rules, "BT-31/BT-63",
            "VAT category #{code} allows no VAT identifier of the seller or of the seller tax representative")
        end
      end

      def check_buyer_identifiers(code, requirement, rules)
        buyer_vat = Mandatory.given?(buyer.vat_identifier)
        case requirement
        when :vat_or_legal_registration
          return if buyer_vat || Mandatory.given?(buyer.legal_registration_id&.value)

          raise BusinessRuleError.new(rules, "BT-48/BT-47",
            "VAT category #{code} needs the buyer's VAT identifier or legal registration identifier")
        when :vat
          return if buyer_vat

          raise BusinessRuleError.new(rules, "BT-48", "VAT category #{code} needs the buyer's VAT identifier")
        when :no_vat
          return unless buyer_vat

          raise BusinessRuleError.new(rules, "BT-48", "VAT category #{code} allows no VAT identifier of the buyer")
        end
      end

      # BR-O-11 to BR-O-14: with O (not subject to VAT), no other category,
      # neither in the VAT breakdown (BR-O-11) nor at a line (BR-O-12), an
      # allowance (BR-O-13) or a charge (BR-O-14)
      def check_not_subject_to_vat_alone
        entries = vat_category_entries
        return unless entries.any? { |_place, vat_category| vat_category.code == "O" }

        others = entries.reject { |_place, vat_category| vat_category.code == "O" }
        return if others.empty?

        rules = ["BR-O-11"] + others.map { |place, _vat_category| "BR-O-#{ENTRY_RULES.fetch(place).last}" }.uniq
        raise BusinessRuleError.new(rules, "BT-151/BT-95/BT-102",
          "VAT category O stands alone, the document also has " \
          "#{others.map { |_place, vat_category| vat_category.code }.uniq.join(", ")}")
      end

      # BR-IC-11 and BR-IC-12: with K (intra-community supply), the actual
      # delivery date (BT-72) or the invoicing period (BG-14), and the deliver
      # to country code (BT-80), which a {DeliverToAddress} always has (BR-57)
      def check_intra_community_supply
        return unless vat_category_entries.any? { |_place, vat_category| vat_category.code == "K" }

        unless delivery_date || invoicing_period
          raise BusinessRuleError.new(["BR-IC-11"], "BT-72/BG-14",
            "VAT category K needs the actual delivery date or the invoicing period")
        end
        return if deliver_to_address

        raise BusinessRuleError.new(["BR-IC-12"], "BT-80", "VAT category K needs the deliver to country code")
      end

      # BR-CO-25: an amount due (BT-115) above 0 needs a due date (BT-9) or
      # payment terms (BT-20). The amount due is derived, so only the
      # document can check it
      def check_amount_due
        return unless amount_due.positive?
        return if due_date || Mandatory.given?(payment_terms)

        raise BusinessRuleError.new(["BR-CO-25"], "BT-9/BT-20",
          "an amount due above 0 needs the payment due date or the payment terms", amount_due.to_s("F"))
      end

      # The VAT accounting currency (BT-6) and the VAT total in it (BT-111):
      # BR-53. BT-111 without BT-6 is refused as well: the writers write it
      # only in BT-6, so it would be lost
      def check_vat_accounting_currency
        if tax_currency_code.nil?
          return if tax_amount_in_tax_currency.nil?

          raise BusinessRuleError.new([], "BT-111",
            "the VAT total in the VAT accounting currency comes with that currency (BT-6)",
            tax_amount_in_tax_currency.to_s("F"))
        end
        return unless tax_amount_in_tax_currency.nil?

        raise BusinessRuleError.new(["BR-53"], "BT-111",
          "a VAT accounting currency (BT-6) comes with the VAT total in it")
      end

      # PEPPOL-EN16931-R005 and R055, for a VAT accounting currency with its
      # VAT total. R055 is checked so that both Schematrons pass: the UBL one
      # takes 0 with either sign, the CII one only with an amount of 0 or more
      def vat_accounting_currency_finding
        return nil if tax_currency_code.nil? || tax_amount_in_tax_currency.nil?

        if tax_currency_code.to_s.strip == currency_code.to_s.strip
          return Finding.new(rule: "PEPPOL-EN16931-R005", business_term: "BT-6",
            requirement: "the VAT accounting currency differs from the invoice currency (BT-5)",
            value: tax_currency_code)
        end
        return nil if vat_total.negative? == tax_amount_in_tax_currency.negative?

        Finding.new(rule: "PEPPOL-EN16931-R055", business_term: "BT-111",
          requirement: "the VAT total in the VAT accounting currency has the sign of the VAT total (BT-110), " \
            "#{vat_total.to_s("F")}", value: tax_amount_in_tax_currency.to_s("F"))
      end

      # PEPPOL-EN16931-R110 and R111: a line period lies inside the invoicing
      # period, where both have a start date (R110) or an end date (R111)
      def line_period_findings
        return [] unless invoicing_period

        lines.select(&:period).flat_map do |line|
          period = line.period
          found = []
          if invoicing_period.start_date && period.start_date && period.start_date < invoicing_period.start_date
            found << Finding.new(rule: "PEPPOL-EN16931-R110", business_term: "BT-134",
              requirement: "the line period of line #{line.id} starts on or after the invoicing period, " \
                "#{invoicing_period.start_date}", value: period.start_date.to_s)
          end
          if invoicing_period.end_date && period.end_date && period.end_date > invoicing_period.end_date
            found << Finding.new(rule: "PEPPOL-EN16931-R111", business_term: "BT-135",
              requirement: "the line period of line #{line.id} ends on or before the invoicing period, " \
                "#{invoicing_period.end_date}", value: period.end_date.to_s)
          end
          found
        end
      end
    end
  end
end
