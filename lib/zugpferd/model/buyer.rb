require_relative "serializable"

module Zugpferd
  module Model
    # Buyer (BG-7).
    #
    # @example
    #   buyer = Buyer.new(name: "Buyer AG")
    #   buyer.identifier = Identifier.new(value: "4000001987658", scheme: "0088")
    #   buyer.electronic_address = Identifier.new(value: "04011000-1234512345-06", scheme: "0204")
    class Buyer
      include Serializable

      # @return [String] BT-44 Buyer name
      # @return [String, nil] BT-45 Buyer trading name
      # @return [Identifier, nil] BT-46 Buyer identifier, with its scheme (BT-46-1)
      # @return [Identifier, nil] BT-47 Buyer legal registration identifier, with its scheme (BT-47-1)
      # @return [String, nil] BT-48 Buyer VAT identifier
      # @return [Identifier, nil] BT-49 Buyer electronic address, with its scheme (BT-49-1)
      # @return [BuyerAddress, nil] BG-8 Buyer postal address
      # @return [BuyerContact, nil] BG-9 Buyer contact
      attr_accessor :name, :trading_name, :identifier, :legal_registration_id,
        :vat_identifier, :electronic_address, :postal_address, :contact

      # @param name [String] BT-44 Buyer name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
