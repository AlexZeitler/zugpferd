require_relative "seller"

module Zugpferd
  module Outgoing
    # Collects a seller for {BillingDocumentBuilder#seller}, so that its
    # address, contact and identifiers are given inside the party they
    # belong to.
    #
    # The builder holds no rules: the address, contact and identifiers are
    # created by their constructors where they are given, and {#to_seller}
    # hands everything to {Seller.new}, which checks that the seller has a
    # name, a postal address and an identification (BR-06, BR-08, BR-CO-26).
    class SellerBuilder
      # The attributes of {Seller.new}, settable in the block as well
      attr_writer :name, :postal_address, :identifiers, :legal_registration_id, :vat_identifier,
        :trading_name, :tax_registration_identifier, :legal_form, :electronic_address, :contact

      # @param attributes [Hash] attributes of {Seller.new}
      def initialize(**attributes)
        @identifiers = []
        attributes.each { |name, value| public_send(:"#{name}=", value) }
      end

      # Sets the postal address (BG-5).
      #
      # @param attributes [Hash] attributes of {SellerAddress.new}
      # @return [SellerAddress]
      def postal_address(**attributes)
        @postal_address = SellerAddress.new(**attributes)
      end

      # Sets the contact (BG-6).
      #
      # @param attributes [Hash] attributes of {SellerContact.new}
      # @return [SellerContact]
      def contact(**attributes)
        @contact = SellerContact.new(**attributes)
      end

      # Adds a seller identifier (BT-29).
      #
      # @param value [String] the identifier
      # @param scheme [String, nil] its scheme (BT-29-1), e.g. "0088"
      # @return [Identifier]
      def identifier(value:, scheme: nil)
        identifier = Identifier.new(value: value, scheme: scheme)
        @identifiers += [identifier]
        identifier
      end

      # Sets the legal registration identifier (BT-30).
      #
      # @param value [String] the identifier
      # @param scheme [String, nil] its scheme (BT-30-1), e.g. "0088"
      # @return [Identifier]
      def legal_registration_id(value:, scheme: nil)
        @legal_registration_id = Identifier.new(value: value, scheme: scheme)
      end

      # Sets the electronic address (BT-34).
      #
      # @param value [String] the address
      # @param scheme [String, nil] its scheme (BT-34-1), e.g. "EM"
      # @return [Identifier]
      def electronic_address(value:, scheme: nil)
        @electronic_address = Identifier.new(value: value, scheme: scheme)
      end

      # @return [Seller]
      # @raise [BusinessRuleError] as {Seller.new}
      def to_seller
        Seller.new(
          name: @name, postal_address: @postal_address, identifiers: @identifiers,
          legal_registration_id: @legal_registration_id, vat_identifier: @vat_identifier,
          trading_name: @trading_name, tax_registration_identifier: @tax_registration_identifier,
          legal_form: @legal_form, electronic_address: @electronic_address, contact: @contact
        )
      end
    end
  end
end
