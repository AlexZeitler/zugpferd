module Zugpferd
  # Checks the credit transfer (BG-17) for the writers. They write the payment
  # account name (BT-85) and the payment service provider identifier (BT-86)
  # with the payment account identifier (BT-84) only.
  module PaymentAccountCheck
    private

    # @param payment [Model::PaymentInstructions, nil] the payment instructions
    # @param syntax [String] the syntax to be written, "UBL" or "CII"
    # @raise [UnwritableValueError] if BT-85 or BT-86 is given without BT-84
    def check_payment_account(payment, syntax)
      return if payment.nil? || payment.account_id

      business_terms = []
      business_terms << "BT-85" if payment.account_name
      business_terms << "BT-86" if payment.payment_service_provider_id
      return if business_terms.empty?

      business_term = business_terms.join(" and ")
      raise UnwritableValueError.new(business_term, syntax: syntax,
        limit: "EN 16931 requires the payment account identifier (BT-84) for a credit transfer (BR-50), " \
               "and the document has none",
        ways_out: ["add BT-84", "leave #{business_term} out"])
    end
  end
end
