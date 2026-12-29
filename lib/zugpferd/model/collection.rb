module Zugpferd
  module Model
    # Checks what is assigned to a collection of a model, such as the lines of
    # a document. A collection starts as an empty Array and takes nothing else.
    # Before, a writer kept any value, and the UBL and CII writers raised
    # +NoMethodError+ when they wrote the document, without naming the
    # attribute: for +nil+, or for a single line assigned without brackets.
    # Now the model raises where the value is assigned, and no writer has to
    # decide what an absent collection means.
    module Collection
      # @param name [Symbol] the attribute, for the error message
      # @param value [Array]
      # @return [Array] +value+
      # @raise [ArgumentError] if +value+ is no Array, also for +nil+
      def self.check(name, value)
        return value if value.is_a?(Array)

        raise ArgumentError, "#{name} must be an Array, got #{InvalidValueError.shorten(value.inspect)}"
      end
    end
  end
end
