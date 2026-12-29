require_relative "serializable"

module Zugpferd
  module Model
    # Credit transfer (BG-17): an account the buyer may pay to. The payment
    # instructions (BG-16) have any number of them; each is a payment means
    # of its own in UBL and CII, with the payment means code of BG-16.
    #
    # @example
    #   CreditTransfer.new(account_id: "DE89370400440532013000", payment_service_provider_id: "COBADEFFXXX")
    class CreditTransfer
      include Serializable

      # @return [String, nil] BT-84 Payment account identifier: an IBAN, or any other account
      # @return [String, nil] BT-85 Payment account name. The writers raise if
      #   the payment account (BT-84) is missing (BR-50)
      # @return [String, nil] BT-86 Payment service provider identifier, such
      #   as the BIC. The writers raise if the payment account (BT-84) is missing
      attr_accessor :account_id, :account_name, :payment_service_provider_id

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
