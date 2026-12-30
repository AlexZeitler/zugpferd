require_relative "checked_copy"
require_relative "code"
require_relative "identifier"
require_relative "mandatory"
require_relative "type_check"

module Zugpferd
  module Outgoing
    Payee = Data.define(:name, :identifier, :legal_registration_id)

    # The payee (BG-10) of an outgoing document: who receives the payment
    # when that is not the seller, e.g. a factoring company.
    #
    # It exists apart from {Model::Payee}, which also holds what a reader
    # found, so that it applies its rule where it is given: it has a name
    # (BR-17). That it differs from the seller, the other half of BR-17,
    # needs the seller and is checked by {BillingDocument}.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] name
    #   @return [String] BT-59 payee name
    # @!attribute [r] identifier
    #   @return [Identifier, nil] BT-60 payee identifier, with its scheme (BT-60-1)
    # @!attribute [r] legal_registration_id
    #   @return [Identifier, nil] BT-61 payee legal registration identifier, with its scheme (BT-61-1)
    class Payee
      include CheckedCopy

      # @raise [BusinessRuleError] if the name is missing (BR-17)
      # @raise [ArgumentError] if an identifier is not an {Identifier}
      def initialize(name:, identifier: nil, legal_registration_id: nil)
        Mandatory.check(name, "BR-17", "BT-59", "the payee has a name")
        super(name: name, identifier: TypeCheck.check(:identifier, identifier, Identifier, optional: true),
              legal_registration_id: TypeCheck.check(:legal_registration_id, legal_registration_id, Identifier,
                optional: true))
      end

      # @return [Array<Finding>] the code list rules whose level depends on
      #   the specification identifier (BT-24), see {Finding}: the schemes of
      #   the identifier (BR-CL-10) and of the legal registration identifier
      #   (BR-CL-11)
      def findings
        [
          Code.finding(identifier&.scheme, "BR-CL-10", "BT-60-1", "ISO 6523 ICD"),
          Code.finding(legal_registration_id&.scheme, "BR-CL-11", "BT-61-1", "ISO 6523 ICD")
        ].compact
      end

      # @return [Model::Payee]
      def to_payee
        Model::Payee.new(name: name, identifier: identifier&.to_identifier,
          legal_registration_id: legal_registration_id&.to_identifier)
      end
    end
  end
end
