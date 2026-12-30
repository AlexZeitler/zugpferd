require_relative "checked_copy"
require_relative "code"
require_relative "mandatory"

module Zugpferd
  module Outgoing
    SellerTaxRepresentativeAddress = Data.define(:country_code, :street_name, :additional_street_name,
      :address_line_3, :city_name, :postal_zone, :country_subdivision)

    # The postal address of the seller tax representative (BG-12) of an
    # outgoing document.
    #
    # It exists apart from {Model::SellerTaxRepresentativeAddress}, which
    # also holds what a reader found, so that it applies its rule where it is
    # given: it contains the tax representative country code (BR-20).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] country_code
    #   @return [String] BT-69 tax representative country code (ISO 3166-1 alpha-2)
    # @!attribute [r] street_name
    #   @return [String, nil] BT-64 tax representative address line 1
    # @!attribute [r] additional_street_name
    #   @return [String, nil] BT-65 tax representative address line 2
    # @!attribute [r] address_line_3
    #   @return [String, nil] BT-164 tax representative address line 3
    # @!attribute [r] city_name
    #   @return [String, nil] BT-66 tax representative city
    # @!attribute [r] postal_zone
    #   @return [String, nil] BT-67 tax representative post code
    # @!attribute [r] country_subdivision
    #   @return [String, nil] BT-68 tax representative country subdivision
    class SellerTaxRepresentativeAddress
      include CheckedCopy

      # @raise [BusinessRuleError] if the country code is missing (BR-20)
      def initialize(country_code:, street_name: nil, additional_street_name: nil, address_line_3: nil,
        city_name: nil, postal_zone: nil, country_subdivision: nil)
        Mandatory.check(country_code, "BR-20", "BT-69",
          "the seller tax representative postal address contains the country code")
        Code.check(country_code, "BR-CL-14", "BT-69", "ISO 3166-1 alpha-2")
        super
      end

      # @return [Model::SellerTaxRepresentativeAddress]
      def to_seller_tax_representative_address
        Model::SellerTaxRepresentativeAddress.new(
          country_code: country_code, street_name: street_name, additional_street_name: additional_street_name,
          address_line_3: address_line_3, city_name: city_name, postal_zone: postal_zone,
          country_subdivision: country_subdivision
        )
      end
    end
  end
end
