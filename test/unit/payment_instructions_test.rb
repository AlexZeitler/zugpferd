require "test_helper"

class PaymentInstructionsTest < Minitest::Test
  include Zugpferd::Model

  # BT-20 is BillingDocument#payment_terms. A caller that still passes the
  # note it was until 0.14 gets an error, not an invoice without its terms
  def test_has_no_note
    assert_raises(NoMethodError) { PaymentInstructions.new(payment_means_code: "58", note: "Zahlbar in 14 Tagen") }
    refute_respond_to PaymentInstructions.new(payment_means_code: "58"), :note
  end
end
