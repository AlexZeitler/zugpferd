module Zugpferd
  module Outgoing
    # Refuses a mandatory value that is missing.
    #
    # Why it exists: a rule such as "the invoice shall contain the seller
    # name" (BR-06) is broken by +nil+ and as well by "" or " ", which a form
    # field gives. The writers would write an empty element, and the
    # recipient's validator would reject the invoice.
    #
    # Benefit: the one place that decides what counts as missing, for every
    # value of {Outgoing} that a rule makes mandatory.
    module Mandatory
      # @param value [Object, nil]
      # @param rule [String] the rule, e.g. "BR-06"
      # @param business_term [String] e.g. "BT-27"
      # @param requirement [String] what the rule requires, for the message
      # @return [Object] +value+
      # @raise [BusinessRuleError] if +value+ is +nil+ or its +to_s+ is blank
      def self.check(value, rule, business_term, requirement)
        return value if given?(value)

        raise BusinessRuleError.new([rule], business_term, requirement)
      end

      # @param value [Object, nil]
      # @return [Boolean] whether +value+ counts as given: not +nil+, and its
      #   +to_s+ not blank
      def self.given?(value)
        !value.nil? && !value.to_s.strip.empty?
      end
    end
  end
end
