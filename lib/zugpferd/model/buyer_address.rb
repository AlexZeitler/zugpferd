require_relative "serializable"

module Zugpferd
  module Model
    # Buyer postal address (BG-8).
    class BuyerAddress
      include Serializable

      # @return [String, nil] BT-50 Buyer address line 1
      # @return [String, nil] BT-51 Buyer address line 2
      # @return [String, nil] BT-163 Buyer address line 3
      # @return [String, nil] BT-52 Buyer city
      # @return [String, nil] BT-53 Buyer post code
      # @return [String, nil] BT-54 Buyer country subdivision, such as a federal state
      # @return [String] BT-55 Buyer country code
      attr_accessor :street_name, :additional_street_name, :address_line_3,
                    :city_name, :postal_zone, :country_subdivision, :country_code

      # @param country_code [String] BT-55 Buyer country code (ISO 3166-1 alpha-2)
      # @param rest [Hash] additional attributes set via accessors
      def initialize(country_code:, **rest)
        @country_code = country_code
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
