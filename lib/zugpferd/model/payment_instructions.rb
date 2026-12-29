require_relative "serializable"

module Zugpferd
  module Model
    # Payment instructions (BG-16) including payment card (BG-18)
    # and direct debit (BG-19) information.
    class PaymentInstructions
      include Serializable

      # @return [String] BT-81 Payment means type code
      # @return [String, nil] BT-83 Remittance information
      # @return [String, nil] BT-84 Payment account identifier: an IBAN, or any other account
      # @return [String, nil] BT-85 Payment account name. The writers raise if
      #   the payment account (BT-84) is missing
      # @return [String, nil] BT-86 Payment service provider identifier, such
      #   as the BIC. The writers raise if the payment account (BT-84) is missing
      # @return [String, nil] BT-20 Payment terms
      # @return [String, nil] BT-87 Payment card primary account number
      # @return [String, nil] BT-88 Payment card holder name
      # @return [String, nil] Card network ID (UBL-only, required in CardAccount)
      # @return [String, nil] BT-89 Mandate reference identifier
      # @return [String, nil] BT-90 Bank assigned creditor identifier
      # @return [String, nil] BT-91 Debited account identifier
      attr_accessor :payment_means_code, :payment_id, :account_id, :account_name,
                    :payment_service_provider_id, :note,
                    :card_account_id, :card_holder_name, :card_network_id,
                    :mandate_reference, :creditor_reference_id,
                    :debited_account_id

      # @param payment_means_code [String] BT-81 Payment means type code
      # @param rest [Hash] additional attributes set via accessors
      def initialize(payment_means_code:, **rest)
        @payment_means_code = payment_means_code
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
