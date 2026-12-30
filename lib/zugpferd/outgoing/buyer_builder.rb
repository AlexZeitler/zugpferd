require_relative "buyer"

module Zugpferd
  module Outgoing
    # Collects a buyer for {BillingDocumentBuilder#buyer}, so that its
    # address, contact and identifier are given inside the party they belong
    # to.
    #
    # The builder holds no rules: the address, contact and identifier are
    # created by their constructors where they are given, and {#to_buyer}
    # hands everything to {Buyer.new}, which checks that the buyer has a
    # name and a postal address (BR-07, BR-10).
    class BuyerBuilder
      # The attributes of {Buyer.new}, settable in the block as well
      attr_writer :name, :postal_address, :identifier, :legal_registration_id, :vat_identifier,
        :trading_name, :electronic_address, :contact

      # @param attributes [Hash] attributes of {Buyer.new}
      def initialize(**attributes)
        attributes.each { |name, value| public_send(:"#{name}=", value) }
      end

      # Sets the postal address (BG-8).
      #
      # @param attributes [Hash] attributes of {BuyerAddress.new}
      # @return [BuyerAddress]
      def postal_address(**attributes)
        @postal_address = BuyerAddress.new(**attributes)
      end

      # Sets the contact (BG-9).
      #
      # @param attributes [Hash] attributes of {BuyerContact.new}
      # @return [BuyerContact]
      def contact(**attributes)
        @contact = BuyerContact.new(**attributes)
      end

      # Sets the buyer identifier (BT-46).
      #
      # @param value [String] the identifier
      # @param scheme [String, nil] its scheme (BT-46-1), e.g. "0088"
      # @return [Identifier]
      def identifier(value:, scheme: nil)
        @identifier = Identifier.new(value: value, scheme: scheme)
      end

      # Sets the legal registration identifier (BT-47).
      #
      # @param value [String] the identifier
      # @param scheme [String, nil] its scheme (BT-47-1), e.g. "0088"
      # @return [Identifier]
      def legal_registration_id(value:, scheme: nil)
        @legal_registration_id = Identifier.new(value: value, scheme: scheme)
      end

      # Sets the electronic address (BT-49).
      #
      # @param value [String] the address
      # @param scheme [String, nil] its scheme (BT-49-1), e.g. "EM"
      # @return [Identifier]
      def electronic_address(value:, scheme: nil)
        @electronic_address = Identifier.new(value: value, scheme: scheme)
      end

      # @return [Buyer]
      # @raise [BusinessRuleError] as {Buyer.new}
      def to_buyer
        Buyer.new(
          name: @name, postal_address: @postal_address, identifier: @identifier,
          legal_registration_id: @legal_registration_id, vat_identifier: @vat_identifier,
          trading_name: @trading_name, electronic_address: @electronic_address, contact: @contact
        )
      end
    end
  end
end
