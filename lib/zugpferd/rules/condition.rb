require_relative "../syntax_binding"

module Zugpferd
  module Rules
    Condition = Data.define(:syntaxes, :test)

    # What a rule tests, and in which syntaxes: the Schematrons of UBL and CII
    # state most rules alike and some differently.
    #
    # @!attribute [r] syntaxes
    #   @return [Array<SyntaxBinding>] the syntaxes it holds in
    # @!attribute [r] test
    #   @return [Proc] a function of the value: whether it keeps the rule
    class Condition
      # @param syntaxes [Array<SyntaxBinding>] every syntax if not given
      # @yieldparam value [Object, nil]
      # @yieldreturn [Boolean] whether the value keeps the rule
      def initialize(syntaxes: SyntaxBinding::ALL, test: nil, &block)
        super(syntaxes: syntaxes.dup.freeze, test: test || block)
      end

      # @param syntax [SyntaxBinding]
      # @return [Boolean]
      def in?(syntax)
        syntaxes.include?(syntax)
      end

      # @param value [Object, nil]
      # @return [Boolean]
      def kept_by?(value)
        test.call(value)
      end
    end
  end
end
