require_relative "checked_copy"

module Zugpferd
  module Outgoing
    BuyerContact = Data.define(:name, :telephone, :email)

    # The contact of the buyer (BG-9) of an outgoing document.
    #
    # EN 16931 has no rule for it. It exists apart from
    # {Model::BuyerContact} so that {Outgoing} uses no class of {Model}: as
    # a Data class it is frozen and compared by its values, so two buyers
    # with the same contact are equal.
    #
    # @!attribute [r] name
    #   @return [String, nil] BT-56 buyer contact point
    # @!attribute [r] telephone
    #   @return [String, nil] BT-57 buyer contact telephone number
    # @!attribute [r] email
    #   @return [String, nil] BT-58 buyer contact email address
    class BuyerContact
      include CheckedCopy

      def initialize(name: nil, telephone: nil, email: nil)
        super
      end

      # @return [Model::BuyerContact]
      def to_buyer_contact
        Model::BuyerContact.new(name: name, telephone: telephone, email: email)
      end
    end
  end
end
