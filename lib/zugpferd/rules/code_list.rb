require_relative "../syntax_binding"
require_relative "../ubl/code_lists"
require_relative "../cii/code_lists"

module Zugpferd
  module Rules
    CodeList = Data.define(:id)

    # A code list rule of EN 16931 (BR-CL-01 to BR-CL-26), as a closed set.
    # The CEN Schematron states the codes per syntax, and they differ, so
    # the codes are asked for with the {SyntaxBinding}.
    #
    # @!attribute [r] id
    #   @return [String] the rule, e.g. "BR-CL-01"
    class CodeList
      # Nobody builds a code list of their own
      private_class_method :new, :[]

      INVOICE_TYPE = new(id: "BR-CL-01")
      AMOUNT_CURRENCY = new(id: "BR-CL-03")
      INVOICE_CURRENCY = new(id: "BR-CL-04")
      TAX_CURRENCY = new(id: "BR-CL-05")
      TAX_POINT_DATE = new(id: "BR-CL-06")
      OBJECT_IDENTIFIER_SCHEME = new(id: "BR-CL-07")
      NOTE_SUBJECT = new(id: "BR-CL-08")
      PARTY_IDENTIFIER_SCHEME = new(id: "BR-CL-10")
      LEGAL_REGISTRATION_SCHEME = new(id: "BR-CL-11")
      ITEM_CLASSIFICATION_SCHEME = new(id: "BR-CL-13")
      COUNTRY = new(id: "BR-CL-14")
      ORIGIN_COUNTRY = new(id: "BR-CL-15")
      PAYMENT_MEANS = new(id: "BR-CL-16")
      VAT_CATEGORY = new(id: "BR-CL-17")
      LINE_VAT_CATEGORY = new(id: "BR-CL-18")
      ALLOWANCE_REASON = new(id: "BR-CL-19")
      CHARGE_REASON = new(id: "BR-CL-20")
      ITEM_IDENTIFIER_SCHEME = new(id: "BR-CL-21")
      VAT_EXEMPTION_REASON = new(id: "BR-CL-22")
      UNIT = new(id: "BR-CL-23")
      MIME = new(id: "BR-CL-24")
      ELECTRONIC_ADDRESS_SCHEME = new(id: "BR-CL-25")
      LOCATION_IDENTIFIER_SCHEME = new(id: "BR-CL-26")

      # Every code list, in the order of the rules
      ALL = [
        INVOICE_TYPE, AMOUNT_CURRENCY, INVOICE_CURRENCY, TAX_CURRENCY, TAX_POINT_DATE, OBJECT_IDENTIFIER_SCHEME,
        NOTE_SUBJECT, PARTY_IDENTIFIER_SCHEME, LEGAL_REGISTRATION_SCHEME, ITEM_CLASSIFICATION_SCHEME, COUNTRY,
        ORIGIN_COUNTRY, PAYMENT_MEANS, VAT_CATEGORY, LINE_VAT_CATEGORY, ALLOWANCE_REASON, CHARGE_REASON,
        ITEM_IDENTIFIER_SCHEME, VAT_EXEMPTION_REASON, UNIT, MIME, ELECTRONIC_ADDRESS_SCHEME, LOCATION_IDENTIFIER_SCHEME
      ].freeze

      # @param syntax [SyntaxBinding]
      # @return [Array<String>] the codes the CEN Schematron of +syntax+ allows
      def codes(syntax)
        (syntax.ubl? ? UBL::CodeLists::CODES : CII::CodeLists::CODES).fetch(id)
      end

      # As the Schematron reads a code: whitespace around it does not count
      # but in a MIME code, case does not count in a VAT exemption reason code
      #
      # @param code [String]
      # @param syntax [SyntaxBinding]
      # @return [Boolean] whether the list has the code
      def include?(code, syntax)
        normalized = code.to_s
        normalized = normalized.strip unless self == MIME
        normalized = normalized.upcase if self == VAT_EXEMPTION_REASON
        codes(syntax).include?(normalized)
      end

      # @raise [NoMethodError] always, see {ALL}
      def with(**)
        raise NoMethodError, "a code list is one of Rules::CodeList::ALL and cannot be changed"
      end
    end
  end
end
