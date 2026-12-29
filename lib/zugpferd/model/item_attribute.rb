require_relative "serializable"

module Zugpferd
  module Model
    # Item attribute (BG-32), e.g. a colour or a size.
    #
    # @example
    #   ItemAttribute.new(name: "Colour", value: "Black")
    class ItemAttribute
      include Serializable

      # @return [String] BT-160 Item attribute name
      # @return [String] BT-161 Item attribute value
      attr_accessor :name, :value

      # @param name [String] BT-160 Item attribute name
      # @param value [String] BT-161 Item attribute value
      def initialize(name:, value:)
        @name = name
        @value = value
      end
    end
  end
end
