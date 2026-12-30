require_relative "../code_list"
require_relative "../specification"
require_relative "finding"

module Zugpferd
  module Outgoing
    # Refuses a code that is not in its code list of EN 16931, e.g. "C62"
    # misspelt as "C26" as a VAT category code (BR-CL-17). A code passes if
    # both the UBL and the CII Schematron take it, so that the document can
    # be written in either syntax.
    #
    # A rule whose level depends on the specification identifier (BT-24),
    # such as BR-CL-23 for unit codes, see {Specification::DEPENDENT_RULES},
    # is not refused where the code is given: {.finding} returns it, and
    # {BillingDocument} decides.
    module Code
      # @param code [String, nil] the code as given; nil is not checked
      # @param rule [String] the code list rule, e.g. "BR-CL-17"
      # @param business_term [String] e.g. "BT-151"
      # @param list [String] the code list, for the message, e.g. "UNTDID 5305"
      # @return [String, nil] +code+
      # @raise [BusinessRuleError] if one of the Schematrons does not take
      #   +code+, unless the level of +rule+ depends on the specification
      #   identifier
      def self.check(code, rule, business_term, list)
        return code if Specification::DEPENDENT_RULES.include?(rule)

        found = finding(code, rule, business_term, list)
        raise found.to_error if found

        code
      end

      # @param (see .check)
      # @return [Finding, nil] the finding for a code one of the Schematrons
      #   does not take, without its level
      def self.finding(code, rule, business_term, list)
        return nil if code.nil?

        missing = CodeList::LISTS.keys.reject { |syntax| CodeList.include?(code, rule, syntax) }
        return nil if missing.empty?

        only = (missing.size == 1) ? ", which the #{missing.first} Schematron does not take" : ""
        Finding.new(rule: rule, business_term: business_term, requirement: "a code of #{list}#{only}", value: code.to_s)
      end

      # A VAT identifier starts with the ISO 3166-1 alpha-2 code of the
      # country that issued it, which for Greece may be EL (BR-CO-09), e.g.
      # "DE123456789"
      #
      # @param vat_identifier [String, nil] nil is not checked
      # @param business_term [String] "BT-31", "BT-48" or "BT-63"
      # @return [String, nil] +vat_identifier+
      # @raise [BusinessRuleError] if the first two characters are no such code
      def self.check_vat_identifier(vat_identifier, business_term)
        return vat_identifier if vat_identifier.nil?

        prefix = vat_identifier.to_s.strip[0, 2]
        return vat_identifier if CodeList::LISTS.keys.all? { |syntax| CodeList.include?(prefix, "BR-CO-09", syntax) }

        raise BusinessRuleError.new(["BR-CO-09"], business_term,
          "a VAT identifier starts with the ISO 3166-1 alpha-2 code of the country that issued it, for Greece also EL",
          vat_identifier.to_s)
      end
    end
  end
end
