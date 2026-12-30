require_relative "checked_copy"
require_relative "code"
require_relative "mandatory"

module Zugpferd
  module Outgoing
    BuyerAddress = Data.define(:country_code, :street_name, :additional_street_name, :address_line_3,
      :city_name, :postal_zone, :country_subdivision)

    # The postal address of the buyer (BG-8) of an outgoing document.
    #
    # It exists apart from {Model::BuyerAddress}, which also holds what a
    # reader found, so that it applies its rule where it is given: it
    # contains the buyer country code (BR-11).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] country_code
    #   @return [String] BT-55 buyer country code (ISO 3166-1 alpha-2)
    # @!attribute [r] street_name
    #   @return [String, nil] BT-50 buyer address line 1
    # @!attribute [r] additional_street_name
    #   @return [String, nil] BT-51 buyer address line 2
    # @!attribute [r] address_line_3
    #   @return [String, nil] BT-163 buyer address line 3
    # @!attribute [r] city_name
    #   @return [String, nil] BT-52 buyer city
    # @!attribute [r] postal_zone
    #   @return [String, nil] BT-53 buyer post code
    # @!attribute [r] country_subdivision
    #   @return [String, nil] BT-54 buyer country subdivision
    class BuyerAddress
      include CheckedCopy

      # @raise [BusinessRuleError] if the country code is missing (BR-11)
      def initialize(country_code:, street_name: nil, additional_street_name: nil, address_line_3: nil,
        city_name: nil, postal_zone: nil, country_subdivision: nil)
        Mandatory.check(country_code, "BR-11", "BT-55", "the buyer postal address contains the country code")
        Code.check(country_code, "BR-CL-14", "BT-55", "ISO 3166-1 alpha-2")
        super
      end

      # @return [Model::BuyerAddress]
      def to_buyer_address
        Model::BuyerAddress.new(
          country_code: country_code, street_name: street_name, additional_street_name: additional_street_name,
          address_line_3: address_line_3, city_name: city_name, postal_zone: postal_zone,
          country_subdivision: country_subdivision
        )
      end
    end
  end
end
