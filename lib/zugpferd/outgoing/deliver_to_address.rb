require_relative "checked_copy"
require_relative "code"
require_relative "mandatory"

module Zugpferd
  module Outgoing
    DeliverToAddress = Data.define(:country_code, :street_name, :additional_street_name, :address_line_3,
      :city_name, :postal_zone, :country_subdivision)

    # The deliver to address (BG-15) of an outgoing document.
    #
    # It exists apart from {Model::DeliverToAddress}, which also holds what
    # a reader found, so that it applies its rule where it is given: it
    # contains the deliver to country code (BR-57).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] country_code
    #   @return [String] BT-80 deliver to country code (ISO 3166-1 alpha-2)
    # @!attribute [r] street_name
    #   @return [String, nil] BT-75 deliver to address line 1
    # @!attribute [r] additional_street_name
    #   @return [String, nil] BT-76 deliver to address line 2
    # @!attribute [r] address_line_3
    #   @return [String, nil] BT-165 deliver to address line 3
    # @!attribute [r] city_name
    #   @return [String, nil] BT-77 deliver to city
    # @!attribute [r] postal_zone
    #   @return [String, nil] BT-78 deliver to post code
    # @!attribute [r] country_subdivision
    #   @return [String, nil] BT-79 deliver to country subdivision
    class DeliverToAddress
      include CheckedCopy

      # @raise [BusinessRuleError] if the country code is missing (BR-57)
      def initialize(country_code:, street_name: nil, additional_street_name: nil, address_line_3: nil,
        city_name: nil, postal_zone: nil, country_subdivision: nil)
        Mandatory.check(country_code, "BR-57", "BT-80", "the deliver to address contains the country code")
        Code.check(country_code, "BR-CL-14", "BT-80", "ISO 3166-1 alpha-2")
        super
      end

      # @return [Model::DeliverToAddress]
      def to_deliver_to_address
        Model::DeliverToAddress.new(
          country_code: country_code, street_name: street_name, additional_street_name: additional_street_name,
          address_line_3: address_line_3, city_name: city_name, postal_zone: postal_zone,
          country_subdivision: country_subdivision
        )
      end
    end
  end
end
