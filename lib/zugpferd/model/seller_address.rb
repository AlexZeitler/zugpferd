require_relative "serializable"

module Zugpferd
  module Model
    # Seller postal address (BG-5).
    class SellerAddress
      include Serializable

      # @return [String, nil] BT-35 Seller address line 1
      # @return [String, nil] BT-36 Seller address line 2
      # @return [String, nil] BT-162 Seller address line 3
      # @return [String, nil] BT-37 Seller city
      # @return [String, nil] BT-38 Seller post code
      # @return [String, nil] BT-39 Seller country subdivision, such as a federal state
      # @return [String] BT-40 Seller country code
      attr_accessor :street_name, :additional_street_name, :address_line_3,
                    :city_name, :postal_zone, :country_subdivision, :country_code

      # @param country_code [String] BT-40 Seller country code (ISO 3166-1 alpha-2)
      # @param rest [Hash] additional attributes set via accessors
      def initialize(country_code:, **rest)
        @country_code = country_code
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
