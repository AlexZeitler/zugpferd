require_relative "rule"

module Zugpferd
  module Rules
    Reading = Data.define(:normalize)

    # How the Schematron reads a code before it compares it. A closed set.
    #
    # @!attribute [r] normalize
    #   @return [Proc] a function of the code
    class Reading
      private_class_method :new, :[]

      TRIMMED = new(normalize: ->(code) { code.strip })
      UPPER_CASE = new(normalize: ->(code) { code.strip.upcase })
      EXACT = new(normalize: ->(code) { code })
    end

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
      # The codes the Schematrons of +syntaxes+ allow, and how they read one
      Codes = Data.define(:syntaxes, :reading, :codes)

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
            Condition.new(syntaxes: list.syntaxes) { |code| code.nil? || list.codes.include?(list.reading.normalize.call(code.to_s)) }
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
    end
  end
end

require_relative "code_lists"
