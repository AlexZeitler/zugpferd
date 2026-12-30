module Zugpferd
  module Rules
    # A value that breaks a rule. It says nothing about what follows: the
    # {Builder} raises it as {BusinessRuleError}, a converter reports it.
    #
    # @!attribute [r] rule
    #   @return [Rule] the rule
    # @!attribute [r] business_term
    #   @return [String] e.g. "BT-131"
    # @!attribute [r] requirement
    #   @return [String] what the rule requires
    # @!attribute [r] value
    #   @return [String, nil] the value, if the rule is about one
    # @!attribute [r] line
    #   @return [String, nil] the line it is at (BT-126), if it is at one
    # @!attribute [r] level
    #   @return [Level, nil] what it means for the specification of the
    #   document, see {RuleSet}; nil for a value that belongs to none yet
    Finding = Data.define(:rule, :business_term, :requirement, :value, :line, :level) do
      def initialize(line: nil, level: nil, **attributes)
        super
      end

      # @return [BusinessRuleError] the error for it, not raised
      def to_error
        BusinessRuleError.new(rule.ids, business_term, line ? "line #{line}: #{requirement}" : requirement, value)
      end

      # @return [String] e.g. 'BT-130: a code of its code list (BR-CL-23), got "Stk"'
      def message
        to_error.message
      end
    end
  end
end
