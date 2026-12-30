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
    Finding = Data.define(:rule, :business_term, :requirement, :value) do
      # @return [BusinessRuleError] the error for it, not raised
      def to_error
        BusinessRuleError.new(rule.ids, business_term, requirement, value)
      end

      # @return [String] e.g. 'BT-130: a code of its code list (BR-CL-23), got "Stk"'
      def message
        to_error.message
      end
    end
  end
end
