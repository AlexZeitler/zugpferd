require_relative "../syntax_binding"
require_relative "finding"

module Zugpferd
  module Rules
    CodeList = Data.define(:id, :ubl, :cii)

    # A code list rule of EN 16931 (BR-CL-01 to BR-CL-26), as a closed set.
    # The CEN Schematron states the codes per syntax, and some differ, so
    # they are asked for with the {SyntaxBinding}. The constants with their
    # codes are generated from it by bin/generate-code-lists.
    #
    # @!attribute [r] id
    #   @return [String] the rule, e.g. "BR-CL-01"
    # @!attribute [r] ubl
    #   @return [Array<String>] the codes the UBL Schematron allows
    # @!attribute [r] cii
    #   @return [Array<String>] the codes the CII Schematron allows
    class CodeList
      # Nobody builds a code list of their own
      private_class_method :new, :[]

      # The same codes in both syntaxes
      def self.both(codes)
        {ubl: codes, cii: codes}
      end
      private_class_method :both

      # @param syntax [SyntaxBinding]
      # @return [Array<String>] the codes the CEN Schematron of +syntax+ allows
      def codes(syntax)
        syntax.ubl? ? ubl : cii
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

      # @param code [String, nil]
      # @param syntax [SyntaxBinding]
      # @param business_term [String] where the code is given, e.g. "BT-130"
      # @return [Finding, nil] nil if the list has the code, or without a code
      def finding(code, syntax, business_term)
        return if code.nil? || include?(code, syntax)

        Finding.new(rule: self, business_term: business_term, requirement: "a code of its code list", value: code.to_s)
      end

      # @raise [NoMethodError] always, see {ALL}
      def with(**)
        raise NoMethodError, "a code list is one of Rules::CodeList::ALL and cannot be changed"
      end

      # Without the codes, which are up to two thousand
      #
      # @return [String]
      def inspect
        "#<#{self.class.name} #{id}>"
      end
      alias_method :to_s, :inspect
    end
  end
end

require_relative "code_lists"
