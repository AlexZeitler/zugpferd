require_relative "checked_copy"
require_relative "code"
require_relative "mandatory"
require_relative "seller_tax_representative_address"
require_relative "type_check"

module Zugpferd
  module Outgoing
    SellerTaxRepresentative = Data.define(:name, :vat_identifier, :postal_address)

    # The seller tax representative party (BG-11) of an outgoing document,
    # who accounts for VAT on behalf of the seller. Its VAT identifier
    # (BT-63) stands in for the seller's where a VAT category requires one,
    # see {BillingDocument}.
    #
    # It exists apart from {Model::SellerTaxRepresentative}, which also holds
    # what a reader found, so that it applies its rules where it is given: it
    # has a name (BR-18), a VAT identifier (BR-56) and a postal address
    # (BR-19) with a country code (BR-20, see {SellerTaxRepresentativeAddress}).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] name
    #   @return [String] BT-62 seller tax representative name
    # @!attribute [r] vat_identifier
    #   @return [String] BT-63 seller tax representative VAT identifier
    # @!attribute [r] postal_address
    #   @return [SellerTaxRepresentativeAddress] BG-12 seller tax representative postal address
    class SellerTaxRepresentative
      include CheckedCopy

      # @raise [BusinessRuleError] if the name (BR-18), the VAT identifier
      #   (BR-56) or the postal address (BR-19) is missing
      # @raise [ArgumentError] if the postal address is not a {SellerTaxRepresentativeAddress}
      def initialize(name:, vat_identifier:, postal_address:)
        Mandatory.check(name, "BR-18", "BT-62", "the seller tax representative has a name")
        Mandatory.check(vat_identifier, "BR-56", "BT-63", "the seller tax representative has a VAT identifier")
        Mandatory.check(postal_address, "BR-19", "BG-12", "the seller tax representative has a postal address")
        Code.check_vat_identifier(vat_identifier, "BT-63")
        super(name: name, vat_identifier: vat_identifier,
              postal_address: TypeCheck.check(:postal_address, postal_address, SellerTaxRepresentativeAddress))
      end

      # @return [Model::SellerTaxRepresentative]
      def to_seller_tax_representative
        Model::SellerTaxRepresentative.new(
          name: name, vat_identifier: vat_identifier,
          postal_address: postal_address.to_seller_tax_representative_address
        )
      end
    end
  end
end
