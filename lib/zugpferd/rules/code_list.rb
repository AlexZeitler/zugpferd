require_relative "rule"

module Zugpferd
  module Rules
    CodeList = Data.define(:id, :lists)

    # A code list of EN 16931 (BR-CL-01 to BR-CL-26), as a closed set. The
    # CEN Schematron states the codes per syntax, and some differ. The
    # constants with their codes are generated from it by
    # bin/generate-code-lists.
    #
    # @!attribute [r] id
    #   @return [String] the rule, e.g. "BR-CL-01"
    # @!attribute [r] lists
    #   @return [Array<Codes>] the codes, once if the syntaxes have the same
    class CodeList
      # The codes the Schematrons of +syntaxes+ allow
      Codes = Data.define(:syntaxes, :codes)

      # Nobody builds a code list of their own
      private_class_method :new, :[]

      # @return [Array<Rule>] the rule of every list, at no particular place
      def self.rules
        ALL.map { |list| list.at(nil) }
      end

      # The rule that a code is of this list, where a business term takes one
      #
      # @param business_term [String] e.g. "BT-130"
      # @return [Rule]
      def at(business_term)
        Rule.new(ids: [id], business_term: business_term, requirement: "a code of its code list", code_list: self,
          conditions: lists.map { |list|
            Condition.new(syntaxes: list.syntaxes) { |code| code.nil? || list.codes.include?(normalize(code)) }
          })
      end

      # @param syntax [SyntaxBinding]
      # @return [Array<String>] the codes the Schematron of +syntax+ allows
      def codes(syntax)
        lists.find { |list| list.syntaxes.include?(syntax) }.codes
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

      private

      # As the Schematron reads a code: whitespace around it does not count
      # but in a MIME code, case does not count in a VAT exemption reason code
      def normalize(code)
        normalized = code.to_s
        normalized = normalized.strip unless self == MIME
        normalized = normalized.upcase if self == VAT_EXEMPTION_REASON
        normalized
      end
    end
  end
end

require_relative "code_lists"
