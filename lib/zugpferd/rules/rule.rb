require "bigdecimal"
require_relative "condition"
require_relative "finding"

module Zugpferd
  module Rules
    Rule = Data.define(:ids, :business_term, :requirement, :conditions, :code_list)

    # A rule of EN 16931, as a pure function of a value, {#finding}: it raises
    # nothing and knows neither who asks nor what follows.
    #
    # A rule that is the same in every syntax takes a block. One that differs
    # takes a {Condition} for each, which names its syntaxes. In a syntax no
    # condition names, there is no such rule.
    #
    # How severe a broken rule is depends on the specification (BT-24), not on
    # the rule, so a rule does not say it.
    #
    # @example The same in every syntax
    #   Rule.new(ids: ["BR-27"], business_term: "BT-146", requirement: "a price is 0 or more") do |price|
    #     price.nil? || !price.negative?
    #   end
    #
    # @example Different in UBL and CII
    #   Rule.new(ids: ["BR-AF-05"], business_term: "BT-152", requirement: "...", conditions: [
    #     Condition.new(syntaxes: [SyntaxBinding::UBL_2_1]) { |rate| rate >= 0 },
    #     Condition.new(syntaxes: [SyntaxBinding::CII_D16B]) { |rate| rate > 0 }
    #   ])
    #
    # @!attribute [r] ids
    #   @return [Array<String>] e.g. ["BR-27"]. Several where EN 16931 states
    #   one rule for several places and the place is not known; none where it
    #   requires a value by its cardinality only
    # @!attribute [r] business_term
    #   @return [String] e.g. "BT-146"
    # @!attribute [r] requirement
    #   @return [String, Proc] what the rule requires, or a function of the
    #   value that says it
    # @!attribute [r] conditions
    #   @return [Array<Condition>]
    # @!attribute [r] code_list
    #   @return [CodeList, nil] the code list, if the rule is about one
    class Rule
      # @param ids [Array<String>]
      # @param business_term [String]
      # @param requirement [String, Proc]
      # @param conditions [Array<Condition>, nil] where it differs per syntax
      # @param code_list [CodeList, nil]
      # @yieldparam value [Object, nil] where it is the same in every syntax
      # @yieldreturn [Boolean] whether the value keeps the rule
      def initialize(ids:, business_term:, requirement:, conditions: nil, code_list: nil, &test)
        conditions ||= [Condition.new(&test)]
        super(ids: ids, business_term: business_term, requirement: requirement, conditions: conditions,
              code_list: code_list)
      end

      # @param value [Object, nil]
      # @param syntax [SyntaxBinding, nil] nil if it is not known yet: a
      #   value then keeps the rule if it does in one of the syntaxes
      # @return [Boolean]
      def kept_by?(value, syntax = nil)
        syntaxes = syntax ? [syntax] : SyntaxBinding::ALL
        syntaxes.any? do |binding|
          conditions.select { |condition| condition.in?(binding) }.all? { |condition| condition.kept_by?(value) }
        end
      end

      # @param value [Object, nil]
      # @param syntax [SyntaxBinding, nil] as for {#kept_by?}
      # @param shown [Object, nil] the value to name, if +value+ is a group
      # @return [Finding, nil] nil if the value keeps the rule
      def finding(value, syntax = nil, shown: value)
        return if kept_by?(value, syntax)

        Finding.new(rule: self, business_term: business_term, value: text(shown),
          requirement: requirement.is_a?(Proc) ? requirement.call(value) : requirement)
      end

      private

      def text(value)
        case value
        when BigDecimal then value.to_s("F")
        when String, Date then value.to_s unless value.to_s.strip.empty?
        end
      end
    end
  end
end
