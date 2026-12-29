require_relative "collection"
require_relative "serializable"

module Zugpferd
  module Model
    # Payment instructions (BG-16) including the credit transfers (BG-17),
    # payment card (BG-18) and direct debit (BG-19) information.
    class PaymentInstructions
      include Serializable

      # @return [String] BT-81 Payment means type code
      # @return [String, nil] BT-82 Payment means text, e.g. "Überweisung"
      # @return [String, nil] BT-83 Remittance information
      # @return [PaymentCard, nil] BG-18 Payment card information
      # @return [DirectDebit, nil] BG-19 Direct debit
      attr_accessor :payment_means_code, :payment_means_text, :payment_id,
        :payment_card, :direct_debit
      # @return [Array<CreditTransfer>] BG-17 Credit transfers, the accounts to pay to
      attr_reader :credit_transfers

      # @param payment_means_code [String] BT-81 Payment means type code
      # @param rest [Hash] additional attributes set via accessors
      def initialize(payment_means_code:, **rest)
        @payment_means_code = payment_means_code
        @credit_transfers = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def credit_transfers=(value)
        @credit_transfers = Collection.check(:credit_transfers, value)
      end
    end
  end
end
