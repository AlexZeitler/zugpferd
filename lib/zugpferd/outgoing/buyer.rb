require_relative "checked_copy"
require_relative "code"
require_relative "identifier"
require_relative "mandatory"
require_relative "buyer_address"
require_relative "buyer_contact"
require_relative "type_check"

module Zugpferd
  module Outgoing
    Buyer = Data.define(:name, :postal_address, :identifier, :legal_registration_id, :vat_identifier,
      :trading_name, :electronic_address, :contact)

    # The buyer (BG-7) of an outgoing document.
    #
    # It exists apart from {Model::Buyer}, which also holds what a reader
    # found, so that it applies its rules where it is given: it has a name
    # (BR-07) and a postal address (BR-10) with a country code (BR-11, see
    # {BuyerAddress}).
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] name
    #   @return [String] BT-44 buyer name
    # @!attribute [r] postal_address
    #   @return [BuyerAddress] BG-8 buyer postal address
    # @!attribute [r] identifier
    #   @return [Identifier, nil] BT-46 buyer identifier, with its scheme (BT-46-1)
    # @!attribute [r] legal_registration_id
    #   @return [Identifier, nil] BT-47 buyer legal registration identifier, with its scheme (BT-47-1)
    # @!attribute [r] vat_identifier
    #   @return [String, nil] BT-48 buyer VAT identifier
    # @!attribute [r] trading_name
    #   @return [String, nil] BT-45 buyer trading name
    # @!attribute [r] electronic_address
    #   @return [Identifier, nil] BT-49 buyer electronic address, with its scheme (BT-49-1)
    # @!attribute [r] contact
    #   @return [BuyerContact, nil] BG-9 buyer contact
    class Buyer
      include CheckedCopy

      # @raise [BusinessRuleError] if the name (BR-07) or the postal address
      #   (BR-10) is missing, or the electronic address has no scheme (BR-63)
      # @raise [ArgumentError] if a value is not of its class
      def initialize(name:, postal_address:, identifier: nil, legal_registration_id: nil, vat_identifier: nil,
        trading_name: nil, electronic_address: nil, contact: nil)
        Mandatory.check(name, "BR-07", "BT-44", "the buyer has a name")
        Mandatory.check(postal_address, "BR-10", "BG-8", "the buyer has a postal address")
        Code.check_vat_identifier(vat_identifier, "BT-48")
        if electronic_address.is_a?(Identifier)
          Mandatory.check(electronic_address.scheme, "BR-63", "BT-49-1", "the electronic address has a scheme identifier")
        end
        super(
          name: name, postal_address: TypeCheck.check(:postal_address, postal_address, BuyerAddress),
          identifier: TypeCheck.check(:identifier, identifier, Identifier, optional: true),
          legal_registration_id: TypeCheck.check(:legal_registration_id, legal_registration_id, Identifier,
            optional: true),
          vat_identifier: vat_identifier, trading_name: trading_name,
          electronic_address: TypeCheck.check(:electronic_address, electronic_address, Identifier, optional: true),
          contact: TypeCheck.check(:contact, contact, BuyerContact, optional: true)
        )
      end

      # @return [Array<Finding>] the code list rules whose level depends on
      #   the specification identifier (BT-24), see {Finding}: the schemes of
      #   the identifier (BR-CL-10), the legal registration identifier
      #   (BR-CL-11) and the electronic address (BR-CL-25)
      def findings
        [
          Code.finding(identifier&.scheme, "BR-CL-10", "BT-46-1", "ISO 6523 ICD"),
          Code.finding(legal_registration_id&.scheme, "BR-CL-11", "BT-47-1", "ISO 6523 ICD"),
          Code.finding(electronic_address&.scheme, "BR-CL-25", "BT-49-1", "the Electronic Address Scheme (EAS) code list")
        ].compact
      end

      # @return [Model::Buyer]
      def to_buyer
        Model::Buyer.new(
          name: name, postal_address: postal_address.to_buyer_address, identifier: identifier&.to_identifier,
          legal_registration_id: legal_registration_id&.to_identifier, vat_identifier: vat_identifier, trading_name: trading_name,
          electronic_address: electronic_address&.to_identifier, contact: contact&.to_buyer_contact
        )
      end
    end
  end
end
