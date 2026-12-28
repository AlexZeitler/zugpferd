require_relative "checked_copy"

module Zugpferd
  module Outgoing
    SellerContact = Data.define(:name, :telephone, :email)

    # The contact of the seller (BG-6) of an outgoing document.
    #
    # EN 16931 has no rule for it. It exists apart from
    # {Model::SellerContact} so that {Outgoing} uses no class of {Model}: as
    # a Data class it is frozen and compared by its values, so two sellers
    # with the same contact are equal.
    #
    # @!attribute [r] name
    #   @return [String, nil] BT-41 seller contact point
    # @!attribute [r] telephone
    #   @return [String, nil] BT-42 seller contact telephone number
    # @!attribute [r] email
    #   @return [String, nil] BT-43 seller contact email address
    class SellerContact
      include CheckedCopy

      def initialize(name: nil, telephone: nil, email: nil)
        super
      end

      # @return [Model::SellerContact]
      def to_seller_contact
        Model::SellerContact.new(name: name, telephone: telephone, email: email)
      end
    end
  end
end
