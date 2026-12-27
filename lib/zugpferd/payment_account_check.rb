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

      elements = []
      elements << "BT-85" if payment.account_name
      elements << "BT-86" if payment.payment_service_provider_id
      return if elements.empty?

      element = elements.join(" and ")
      raise UnwritableValueError.new(element, syntax: syntax,
        limit: "EN 16931 requires the payment account identifier (BT-84) for a credit transfer (BR-50), " \
               "and the document has none",
        ways_out: ["add BT-84", "leave #{element} out"])
    end
  end
end
