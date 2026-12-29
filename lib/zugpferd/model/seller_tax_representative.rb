require_relative "serializable"

module Zugpferd
  module Model
    # Seller tax representative party (BG-11), who accounts for VAT on behalf
    # of a seller without a VAT registration in the buyer's country. Its VAT
    # identifier (BT-63) then stands in for the seller's in BR-S-02 and the
    # other rules that require one.
    #
    # @example
    #   SellerTaxRepresentative.new(
    #     name: "Tax Rep GmbH", vat_identifier: "DE123456789",
    #     postal_address: SellerTaxRepresentativeAddress.new(country_code: "DE")
    #   )
    class SellerTaxRepresentative
      include Serializable

      # @return [String] BT-62 Seller tax representative name
      # @return [String, nil] BT-63 Seller tax representative VAT identifier
      # @return [SellerTaxRepresentativeAddress, nil] BG-12 Seller tax representative postal address
      attr_accessor :name, :vat_identifier, :postal_address

      # @param name [String] BT-62 Seller tax representative name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
