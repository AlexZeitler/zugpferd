require_relative "../rules/mandatory"

module Zugpferd
  module Builder
    # Raises what a rule of {Rules} finds, where the caller gives the value.
    module RuleCheck
      # @param rule [Rules::Rule]
      # @param value [Object, nil]
      # @param syntax [SyntaxBinding, nil] nil where the target is not known
      # @param shown [Object, nil] the value to name, if +value+ is a group
      # @return [Object, nil] +value+
      # @raise [BusinessRuleError] if +value+ breaks +rule+
      def self.check(rule, value, syntax = nil, shown: value)
        finding = rule.finding(value, syntax, shown: shown)
        raise finding.to_error if finding

        value
      end
    end
  end
end
