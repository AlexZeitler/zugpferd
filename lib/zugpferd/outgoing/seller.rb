require_relative "checked_copy"
require_relative "identifier"
require_relative "mandatory"
require_relative "seller_address"
require_relative "seller_contact"
require_relative "type_check"

module Zugpferd
  module Outgoing
    Seller = Data.define(:name, :postal_address, :identifiers, :legal_registration_id, :vat_identifier,
      :trading_name, :tax_registration_identifier, :legal_form, :electronic_address,
      :contact)

    # The seller (BG-4) of an outgoing document.
    #
    # It exists apart from {Model::Seller}, which also holds what a reader
    # found, so that a seller the recipient cannot identify is refused where
    # it is given: it has a name (BR-06), a postal address (BR-08) with a
    # country code (BR-09, see {SellerAddress}), and a seller identifier
    # (BT-29), a legal registration identifier (BT-30) or a VAT identifier
    # (BT-31), by which the buyer can tell who sent the invoice (BR-CO-26).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] name
    #   @return [String] BT-27 seller name
    # @!attribute [r] postal_address
    #   @return [SellerAddress] BG-5 seller postal address
    # @!attribute [r] identifiers
    #   @return [Array<Identifier>] BT-29 seller identifiers, each with its scheme (BT-29-1), frozen
    # @!attribute [r] legal_registration_id
    #   @return [String, nil] BT-30 seller legal registration identifier
    # @!attribute [r] vat_identifier
    #   @return [String, nil] BT-31 seller VAT identifier
    # @!attribute [r] trading_name
    #   @return [String, nil] BT-28 seller trading name
    # @!attribute [r] tax_registration_identifier
    #   @return [String, nil] BT-32 seller tax registration identifier
    # @!attribute [r] legal_form
    #   @return [String, nil] BT-33 seller additional legal information
    # @!attribute [r] electronic_address
    #   @return [Identifier, nil] BT-34 seller electronic address, with its scheme (BT-34-1)
    # @!attribute [r] contact
    #   @return [SellerContact, nil] BG-6 seller contact
    class Seller
      include CheckedCopy

      # @raise [BusinessRuleError] if the name (BR-06) or the postal address
      #   (BR-08) is missing, or if there is neither a seller identifier, a
      #   legal registration identifier nor a VAT identifier (BR-CO-26)
      # @raise [ArgumentError] if a value is not of its class
      def initialize(name:, postal_address:, identifiers: [], legal_registration_id: nil, vat_identifier: nil,
        trading_name: nil, tax_registration_identifier: nil, legal_form: nil,
        electronic_address: nil, contact: nil)
        Mandatory.check(name, "BR-06", "BT-27", "the seller has a name")
        Mandatory.check(postal_address, "BR-08", "BG-5", "the seller has a postal address")
        super(
          name: name, postal_address: TypeCheck.check(:postal_address, postal_address, SellerAddress),
          identifiers: TypeCheck.check_all(:identifiers, identifiers, Identifier),
          legal_registration_id: legal_registration_id, vat_identifier: vat_identifier,
          trading_name: trading_name, tax_registration_identifier: tax_registration_identifier,
          legal_form: legal_form,
          electronic_address: TypeCheck.check(:electronic_address, electronic_address, Identifier, optional: true),
          contact: TypeCheck.check(:contact, contact, SellerContact, optional: true)
        )
        check_identification
      end

      # @return [Model::Seller]
      def to_seller
        Model::Seller.new(
          name: name, postal_address: postal_address.to_seller_address,
          identifiers: identifiers.map(&:to_identifier),
          legal_registration_id: legal_registration_model, vat_identifier: vat_identifier,
          trading_name: trading_name, tax_registration_identifier: tax_registration_identifier,
          legal_form: legal_form, electronic_address: electronic_address&.to_identifier,
          contact: contact&.to_seller_contact
        )
      end

      private

      # BT-30 as {Model::Identifier}, without a scheme
      def legal_registration_model
        Model::Identifier.new(value: legal_registration_id) if legal_registration_id
      end

      def check_identification
        return if identifiers.any? || legal_registration_id || vat_identifier

        raise BusinessRuleError.new(["BR-CO-26"], "BT-29/BT-30/BT-31",
          "the seller has a seller identifier, a legal registration identifier " \
          "or a VAT identifier")
      end
    end
  end
end
