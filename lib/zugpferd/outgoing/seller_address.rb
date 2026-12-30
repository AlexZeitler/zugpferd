require_relative "checked_copy"
require_relative "code"
require_relative "mandatory"

module Zugpferd
  module Outgoing
    SellerAddress = Data.define(:country_code, :street_name, :additional_street_name, :address_line_3,
      :city_name, :postal_zone, :country_subdivision)

    # The postal address of the seller (BG-5) of an outgoing document.
    #
    # It exists apart from {Model::SellerAddress}, which also holds what a
    # reader found, so that it applies its rule where it is given: it
    # contains the seller country code (BR-09).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] country_code
    #   @return [String] BT-40 seller country code (ISO 3166-1 alpha-2)
    # @!attribute [r] street_name
    #   @return [String, nil] BT-35 seller address line 1
    # @!attribute [r] additional_street_name
    #   @return [String, nil] BT-36 seller address line 2
    # @!attribute [r] address_line_3
    #   @return [String, nil] BT-162 seller address line 3
    # @!attribute [r] city_name
    #   @return [String, nil] BT-37 seller city
    # @!attribute [r] postal_zone
    #   @return [String, nil] BT-38 seller post code
    # @!attribute [r] country_subdivision
    #   @return [String, nil] BT-39 seller country subdivision
    class SellerAddress
      include CheckedCopy

      # @raise [BusinessRuleError] if the country code is missing (BR-09)
      def initialize(country_code:, street_name: nil, additional_street_name: nil, address_line_3: nil,
        city_name: nil, postal_zone: nil, country_subdivision: nil)
        Mandatory.check(country_code, "BR-09", "BT-40", "the seller postal address contains the country code")
        Code.check(country_code, "BR-CL-14", "BT-40", "ISO 3166-1 alpha-2")
        super
      end

      # @return [Model::SellerAddress]
      def to_seller_address
        Model::SellerAddress.new(
          country_code: country_code, street_name: street_name, additional_street_name: additional_street_name,
          address_line_3: address_line_3, city_name: city_name, postal_zone: postal_zone,
          country_subdivision: country_subdivision
        )
      end
    end
  end
end
