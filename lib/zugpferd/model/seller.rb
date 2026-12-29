require_relative "collection"
require_relative "serializable"

module Zugpferd
  module Model
    # Seller (BG-4).
    #
    # @example
    #   seller = Seller.new(name: "Seller GmbH")
    #   seller.identifiers << Identifier.new(value: "4000001123452", scheme: "0088")
    #   seller.electronic_address = Identifier.new(value: "seller@example.com", scheme: "EM")
    class Seller
      include Serializable

      # @return [String] BT-27 Seller name
      # @return [String, nil] BT-28 Seller trading name
      # @return [Identifier, nil] BT-30 Seller legal registration identifier, with its scheme (BT-30-1)
      # @return [String, nil] BT-31 Seller VAT identifier
      # @return [String, nil] BT-32 Seller tax registration identifier
      # @return [String, nil] BT-33 Seller additional legal information
      # @return [Identifier, nil] BT-34 Seller electronic address, with its scheme (BT-34-1)
      # @return [SellerAddress, nil] BG-5 Seller postal address
      # @return [SellerContact, nil] BG-6 Seller contact
      attr_accessor :name, :trading_name, :legal_registration_id, :vat_identifier,
        :tax_registration_identifier, :legal_form, :electronic_address,
        :postal_address, :contact
      # @return [Array<Identifier>] BT-29 Seller identifiers, each with its scheme (BT-29-1)
      attr_reader :identifiers

      # @param name [String] BT-27 Seller name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        @identifiers = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def identifiers=(value)
        @identifiers = Collection.check(:identifiers, value)
      end
    end
  end
end
