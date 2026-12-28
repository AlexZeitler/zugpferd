module Zugpferd
  module Outgoing
    # Makes +with+ of a Data class check the rules of its +initialize+, as
    # +new+ does, on every Ruby the gem supports.
    #
    # The values of an outgoing document are Data classes: frozen, compared
    # by their values, with +to_h+, +with+ and pattern matching. Each checks
    # its rules in +initialize+. Ruby 3.2's Data#with copies the values
    # without calling +initialize+, so a copy could break a rule that the
    # original kept (since Ruby 3.3 it calls +initialize+). This module lets
    # +with+ go through +new+.
    #
    # @example
    #   VatCategory.standard(19).with(rate: 0)  # raises BusinessRuleError, also on Ruby 3.2
    module CheckedCopy
      # A copy with some values changed, created and checked as by +new+.
      #
      # @param changes [Hash] the values to change
      # @return [self] +self+ without changes, else a new value
      # @raise [BusinessRuleError] if the copy breaks a rule
      def with(**changes)
        return self if changes.empty?

        self.class.new(**to_h, **changes)
      end
    end
  end
end
