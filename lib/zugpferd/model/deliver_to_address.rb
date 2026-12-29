require_relative "serializable"

module Zugpferd
  module Model
    # Deliver to address (BG-15).
    class DeliverToAddress
      include Serializable

      # @return [String, nil] BT-75 Deliver to address line 1
      # @return [String, nil] BT-76 Deliver to address line 2
      # @return [String, nil] BT-165 Deliver to address line 3
      # @return [String, nil] BT-77 Deliver to city
      # @return [String, nil] BT-78 Deliver to post code
      # @return [String, nil] BT-79 Deliver to country subdivision, such as a federal state
      # @return [String] BT-80 Deliver to country code
      attr_accessor :street_name, :additional_street_name, :address_line_3,
                    :city_name, :postal_zone, :country_subdivision, :country_code

      # @param country_code [String] BT-80 Deliver to country code (ISO 3166-1 alpha-2)
      # @param rest [Hash] additional attributes set via accessors
      def initialize(country_code:, **rest)
        @country_code = country_code
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
