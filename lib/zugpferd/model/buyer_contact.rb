require_relative "serializable"

module Zugpferd
  module Model
    # Buyer contact (BG-9).
    class BuyerContact
      include Serializable

      # @return [String, nil] BT-56 Buyer contact point
      # @return [String, nil] BT-57 Buyer contact telephone number
      # @return [String, nil] BT-58 Buyer contact email address
      attr_accessor :name, :telephone, :email

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
