module Zugpferd
  module Outgoing
    # Refuses a value of another class where an outgoing value expects one
    # of its own, e.g. a {Model::Seller} or a Hash as the seller of a
    # {BillingDocument}.
    #
    # Why it exists: such a value would skip the rules of the class it
    # stands for, and fail late, in a writer, or not at all.
    #
    # Benefit: the one place of that check and its message.
    module TypeCheck
      # @param name [Symbol] the attribute, for the message
      # @param value [Object, nil]
      # @param klass [Class] the class +value+ must be of
      # @param optional [Boolean] whether +nil+ is taken
      # @return [Object, nil] +value+
      # @raise [ArgumentError] if +value+ is not of +klass+
      def self.check(name, value, klass, optional: false)
        return value if value.is_a?(klass) || (optional && value.nil?)

        raise ArgumentError, "#{name} must be #{"nil or " if optional}a #{short_name(klass)}, " \
                             "got #{InvalidValueError.shorten(value.inspect)}"
      end

      # @param name [Symbol] the attribute, for the message
      # @param values [Array]
      # @param klass [Class] the class of each element
      # @return [Array] a frozen copy of +values+
      # @raise [ArgumentError] if +values+ is no Array or holds a value of
      #   another class
      def self.check_all(name, values, klass)
        return values.dup.freeze if values.is_a?(Array) && values.all? { |value| value.is_a?(klass) }

        raise ArgumentError, "#{name} must be an Array of #{short_name(klass)}, " \
                             "got #{InvalidValueError.shorten(values.inspect)}"
      end

      def self.short_name(klass)
        klass.name.delete_prefix("Zugpferd::")
      end
      private_class_method :short_name
    end
  end
end
