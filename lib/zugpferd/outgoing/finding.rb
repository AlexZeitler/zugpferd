module Zugpferd
  module Outgoing
    Finding = Data.define(:rule, :business_term, :requirement, :value, :level)

    # A rule a value of an outgoing document breaks whose level depends on
    # the specification identifier (BT-24), e.g. a unit code outside
    # BR-CL-23, which KoSIT validates as a warning in an XRechnung and CEN as
    # fatal. A value does not know the identifier, so it does not raise for
    # such a rule where it is given: it returns a finding from +#findings+,
    # and {BillingDocument} decides by its identifier, see {Specification}.
    # A fatal finding raises {BusinessRuleError} there, the others are
    # {BillingDocument#warnings}.
    #
    # @!attribute [r] rule
    #   @return [String] the rule, e.g. "BR-CL-23"; for a code, the
    #   XRechnung rule that takes the place of the CEN one where it does,
    #   e.g. "BR-DEX-04"
    # @!attribute [r] business_term
    #   @return [String] e.g. "BT-130"
    # @!attribute [r] requirement
    #   @return [String] what the rule requires, naming the line or the
    #   allowance where it is one of several
    # @!attribute [r] value
    #   @return [String, nil] the value as given, if the rule is about one
    # @!attribute [r] level
    #   @return [Symbol, nil] :fatal, :warning or :information, see
    #   {Specification::LEVELS}; nil until the document decides it
    class Finding
      # @param rule [String]
      # @param business_term [String]
      # @param requirement [String]
      # @param value [String, nil]
      # @param level [Symbol, nil]
      def initialize(rule:, business_term:, requirement:, value: nil, level: nil)
        super
      end

      # @return [BusinessRuleError] the error a fatal finding raises
      def to_error
        BusinessRuleError.new([rule], business_term, requirement, value)
      end

      # @return [String] as the message of {BusinessRuleError}, with the level
      def message
        "#{level}: #{to_error.message}"
      end
    end
  end
end
