require_relative "serializable"

module Zugpferd
  module Model
    # Seller tax representative postal address (BG-12).
    class SellerTaxRepresentativeAddress
      include Serializable

      # @return [String, nil] BT-64 Tax representative address line 1
      # @return [String, nil] BT-65 Tax representative address line 2
      # @return [String, nil] BT-164 Tax representative address line 3
      # @return [String, nil] BT-66 Tax representative city
      # @return [String, nil] BT-67 Tax representative post code
      # @return [String, nil] BT-68 Tax representative country subdivision, such as a federal state
      # @return [String] BT-69 Tax representative country code
      attr_accessor :street_name, :additional_street_name, :address_line_3,
        :city_name, :postal_zone, :country_subdivision, :country_code

      # @param country_code [String] BT-69 Tax representative country code (ISO 3166-1 alpha-2)
      # @param rest [Hash] additional attributes set via accessors
      def initialize(country_code:, **rest)
        @country_code = country_code
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
