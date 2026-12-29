require_relative "serializable"

module Zugpferd
  module Model
    # Direct debit (BG-19): the seller or the payee collects the payment from
    # the buyer's account. UBL allows one mandate per document (UBL-SR-55).
    #
    # UBL writes the creditor identifier (BT-90) as a party identifier with
    # the scheme SEPA: of the payee if there is one, else of the seller.
    #
    # @example
    #   DirectDebit.new(mandate_reference: "MANDATE-1", creditor_reference_id: "DE98ZZZ09999999999",
    #     debited_account_id: "DE02100100109307118603")
    class DirectDebit
      include Serializable

      # @return [String, nil] BT-89 Mandate reference identifier
      # @return [String, nil] BT-90 Bank assigned creditor identifier
      # @return [String, nil] BT-91 Debited account identifier
      attr_accessor :mandate_reference, :creditor_reference_id, :debited_account_id

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
