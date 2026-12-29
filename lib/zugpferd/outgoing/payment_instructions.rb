require_relative "checked_copy"

module Zugpferd
  module Outgoing
    PaymentInstructions = Data.define(:payment_means_code, :payment_id, :account_id, :account_name,
      :payment_service_provider_id, :card_account_id, :card_holder_name,
      :card_network_id, :mandate_reference, :creditor_reference_id,
      :debited_account_id)

    # The payment instructions (BG-16) of an outgoing document, with the
    # credit transfer (BG-17), payment card (BG-18) and direct debit (BG-19).
    #
    # It exists apart from {Model::PaymentInstructions}, which also holds
    # what a reader found, so that a group without its mandatory value is
    # refused where it is given: the payment account name (BT-85) and the
    # payment service provider (BT-86) only with the payment account
    # (BT-84, BR-50), the card holder name (BT-88) only with the card number
    # (BT-87, which EN 16931 requires in BG-18). The writers would otherwise
    # refuse them with {UnwritableValueError}, after the document was built.
    #
    # It is a Data class, see {CheckedCopy}.
    #
    # @!attribute [r] payment_means_code
    #   @return [String] BT-81 payment means type code
    # @!attribute [r] payment_id
    #   @return [String, nil] BT-83 remittance information
    # @!attribute [r] account_id
    #   @return [String, nil] BT-84 payment account identifier: an IBAN, or any other account
    # @!attribute [r] account_name
    #   @return [String, nil] BT-85 payment account name
    # @!attribute [r] payment_service_provider_id
    #   @return [String, nil] BT-86 payment service provider identifier, such as the BIC
    # @!attribute [r] card_account_id
    #   @return [String, nil] BT-87 payment card primary account number
    # @!attribute [r] card_holder_name
    #   @return [String, nil] BT-88 payment card holder name
    # @!attribute [r] card_network_id
    #   @return [String, nil] card network (UBL only)
    # @!attribute [r] mandate_reference
    #   @return [String, nil] BT-89 mandate reference identifier
    # @!attribute [r] creditor_reference_id
    #   @return [String, nil] BT-90 bank assigned creditor identifier
    # @!attribute [r] debited_account_id
    #   @return [String, nil] BT-91 debited account identifier
    class PaymentInstructions
      include CheckedCopy

      # @raise [BusinessRuleError] if BT-85 or BT-86 comes without BT-84
      #   (BR-50), or BT-88 without BT-87
      def initialize(payment_means_code:, payment_id: nil, account_id: nil, account_name: nil,
        payment_service_provider_id: nil, card_account_id: nil, card_holder_name: nil,
        card_network_id: nil, mandate_reference: nil, creditor_reference_id: nil,
        debited_account_id: nil)
        super
        check_account
        check_card
      end

      # @return [Model::PaymentInstructions]
      def to_payment_instructions
        Model::PaymentInstructions.new(
          payment_means_code: payment_means_code, payment_id: payment_id,
          credit_transfers: credit_transfer_models, payment_card: payment_card_model,
          direct_debit: direct_debit_model
        )
      end

      private

      # BG-18, if there is a card number
      def payment_card_model
        return unless card_account_id

        Model::PaymentCard.new(account_id: card_account_id, holder_name: card_holder_name, network_id: card_network_id)
      end

      # BG-19, if it has any value
      def direct_debit_model
        return unless mandate_reference || creditor_reference_id || debited_account_id

        Model::DirectDebit.new(mandate_reference: mandate_reference, creditor_reference_id: creditor_reference_id,
          debited_account_id: debited_account_id)
      end

      # One credit transfer (BG-17) with the account, if there is one
      def credit_transfer_models
        return [] unless account_id

        [Model::CreditTransfer.new(account_id: account_id, account_name: account_name,
          payment_service_provider_id: payment_service_provider_id)]
      end

      def check_account
        return if account_id

        business_terms = []
        business_terms << "BT-85" if account_name
        business_terms << "BT-86" if payment_service_provider_id
        return if business_terms.empty?

        raise BusinessRuleError.new(["BR-50"], business_terms.join("/"),
          "a credit transfer (BG-17) has the payment account identifier (BT-84)")
      end

      # BT-87 is mandatory in BG-18 by its cardinality, which has no rule number
      def check_card
        return if card_account_id || card_holder_name.nil?

        raise BusinessRuleError.new([], "BT-88",
          "the payment card information (BG-18) has the primary account number (BT-87)")
      end
    end
  end
end
