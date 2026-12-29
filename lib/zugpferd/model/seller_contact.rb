require_relative "serializable"

module Zugpferd
  module Model
    # Seller contact (BG-6).
    class SellerContact
      include Serializable

      # @return [String, nil] BT-41 Seller contact point
      # @return [String, nil] BT-42 Seller contact telephone number
      # @return [String, nil] BT-43 Seller contact email address
      attr_accessor :name, :telephone, :email

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
