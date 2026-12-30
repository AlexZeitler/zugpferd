require "test_helper"

# What an outgoing document derives from its lines, allowances and charges:
# the totals (BR-CO-10 to BR-CO-16) and the VAT breakdown (BR-CO-17,
# BR-CO-18, x-01, x-08), the VAT amounts the caller gives (BR-CO-17), and
# how the writers get them.
class BuilderBillingDocumentTest < Minitest::Test
  include OutgoingSample

  Builder = Zugpferd::Builder
  STANDARD = VatCategory.standard(19)
  REDUCED = VatCategory.standard(7)

  def test_derives_the_totals
    document = outgoing_document(prepaid_amount: "20.00", rounding_amount: "0.01") do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
      invoice.line(**sample_line("2", "50.00"), vat_category: REDUCED)
      invoice.allowance(amount: "10.00", vat_category: STANDARD, reason: "Discount")
      invoice.charge(amount: "5.00", vat_category: REDUCED, reason: "Freight")
    end

    assert_equal BigDecimal(150), document.line_net_total
    assert_equal BigDecimal(10), document.allowance_total
    assert_equal BigDecimal(5), document.charge_total
    assert_equal BigDecimal(145), document.total_without_vat
    # 90.00 x 19 % = 17.10, 55.00 x 7 % = 3.85
    assert_equal BigDecimal("20.95"), document.vat_total
    assert_equal BigDecimal("165.95"), document.total_with_vat
    assert_equal BigDecimal("145.96"), document.amount_due
  end

  def test_has_no_allowance_or_charge_total_without_entries
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) }

    assert_nil document.allowance_total
    assert_nil document.charge_total
    assert_equal BigDecimal(119), document.amount_due
  end

  def test_breaks_vat_down_by_category_and_rate_in_order_of_appearance
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      invoice.line(**sample_line("2", "20.00"), vat_category: VatCategory.zero_rated)
      invoice.line(**sample_line("3", "30.00"), vat_category: REDUCED)
      invoice.line(**sample_line("4", "40.00"), vat_category: STANDARD)
    end

    assert_equal [%w[S 19 50 9.5], %w[Z 0 20 0], %w[S 7 30 2.1]], breakdown(document)
  end

  def test_rounds_the_vat_of_a_category_half_up
    # 0.05 x 10 % = 0.005
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "0.05"), vat_category: VatCategory.standard(10))
    end

    assert_equal [%w[S 10 0.05 0.01]], breakdown(document)
  end

  def test_rounds_a_negative_vat_away_from_zero
    ten_percent = VatCategory.standard(10)
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "1.00"), vat_category: ten_percent)
      invoice.allowance(amount: "1.05", vat_category: ten_percent, reason: "Discount")
    end

    assert_equal [%w[S 10 -0.05 -0.01]], breakdown(document)
  end

  def test_takes_the_exemption_reason_into_the_breakdown
    exempt = VatCategory.exempt(reason: "Exempt", reason_code: "VATEX-EU-132")
    subtotal = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: exempt) }
      .vat_breakdown.first

    assert_equal %w[Exempt VATEX-EU-132], [subtotal.exemption_reason, subtotal.exemption_reason_code]
  end

  def test_writes_the_rate_of_o_as_zero_in_the_breakdown_only
    not_subject = VatCategory.not_subject(reason: "Not subject to VAT")
    billing_document = outgoing_document(seller_vat_identifier: nil) do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: not_subject)
    end.to_billing_document

    assert_equal BigDecimal(0), billing_document.tax_breakdown.subtotals.first.percent
    assert_nil billing_document.line_items.first.item.tax_percent
  end

  def test_refuses_two_exemption_reasons_for_one_category_when_built
    error = assert_raises(Zugpferd::BusinessRuleError) do
      outgoing_document do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: VatCategory.exempt(reason: "Medical"))
        invoice.line(**sample_line("2", "10.00"), vat_category: VatCategory.exempt(reason: "Education"))
      end
    end

    assert_equal ["BR-E-01"], error.rules
  end

  # BT-117 given by the caller (BR-CO-17)

  def test_uses_a_given_vat_amount_that_lies_less_than_one_from_the_derived_one
    # Three lines of 0.05 at 10 %, rounded per line: 3 x 0.01 instead of 0.02
    document = outgoing_document do |invoice|
      3.times { |index| invoice.line(**sample_line((index + 1).to_s, "0.05"), vat_category: VatCategory.standard(10)) }
      invoice.vat_amount(VatCategory.standard(10), "0.03")
    end

    assert_equal [%w[S 10 0.15 0.03]], breakdown(document)
    assert_equal BigDecimal("0.03"), document.vat_total
    assert_equal BigDecimal("0.18"), document.amount_due
  end

  def test_derives_the_vat_amount_of_the_categories_not_given
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
      invoice.line(**sample_line("2", "100.00"), vat_category: REDUCED)
      invoice.vat_amount(STANDARD, "19.10")
    end

    assert_equal [%w[S 19 100 19.1], %w[S 7 100 7]], breakdown(document)
  end

  def test_refuses_a_given_vat_amount_one_or_more_from_the_derived_one
    [BigDecimal("20.00"), BigDecimal("18.00")].each do |given|
      error = assert_raises(Zugpferd::BusinessRuleError) do
        outgoing_document do |invoice|
          invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
          invoice.vat_amount(STANDARD, given)
        end
      end

      assert_equal ["BR-CO-17"], error.rules
      assert_equal "BT-117", error.business_term
    end
  end

  # BR-CO-17 rounds the amount, so 0.49 passes the Schematron
  def test_a_given_vat_amount_at_a_rate_of_zero_rounds_to_zero
    with_vat_amount = lambda do |amount|
      outgoing_document do |invoice|
        invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.zero_rated)
        invoice.vat_amount(VatCategory.zero_rated, amount)
      end
    end

    assert_equal BigDecimal("0.49"), with_vat_amount.call("0.49").vat_total
    assert_equal ["BR-CO-17"], assert_raises(Zugpferd::BusinessRuleError) { with_vat_amount.call("0.50") }.rules
  end

  def test_refuses_a_given_vat_amount_with_a_third_decimal
    error = assert_raises(Zugpferd::BusinessRuleError) do
      outgoing_document do |invoice|
        invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
        invoice.vat_amount(STANDARD, "19.001")
      end
    end

    assert_equal ["BR-DEC-20"], error.rules
  end

  def test_refuses_a_vat_amount_for_a_category_no_line_has
    error = assert_raises(ArgumentError) do
      outgoing_document do |invoice|
        invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
        invoice.vat_amount(REDUCED, "7.00")
      end
    end

    assert_match(/S at 7 %/, error.message)
  end

  # Classes of Builder, none of Model

  def test_refuses_values_of_another_class
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "1.00"), vat_category: STANDARD) }
    model_seller = document.to_billing_document.seller

    assert_raises(ArgumentError) { document.with(seller: model_seller) }
    assert_raises(ArgumentError) { document.with(buyer: nil) }
    assert_raises(ArgumentError) { document.with(preceding_invoices: [{number: "RE-0"}]) }
    assert_raises(ArgumentError) { document.with(lines: [document.lines.first.to_line_item]) }
  end

  def test_hands_the_parties_and_payment_to_the_billing_document_as_model_classes
    billing_document = outgoing_document(payment_terms: "14 days net") do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
      invoice.deliver_to_address(country_code: "AT", city_name: "Vienna")
      invoice.preceding_invoice(number: "RE-0", issue_date: Date.new(2024, 5, 15))
      invoice.additional_document(id: "TIMESHEET-1")
    end.to_billing_document

    assert_instance_of Zugpferd::Model::Seller, billing_document.seller
    assert_instance_of Zugpferd::Model::SellerAddress, billing_document.seller.postal_address
    assert_instance_of Zugpferd::Model::SellerContact, billing_document.seller.contact
    assert_equal ["seller@example.com", "EM"],
      [billing_document.seller.electronic_address.value, billing_document.seller.electronic_address.scheme]
    assert_instance_of Zugpferd::Model::Buyer, billing_document.buyer
    assert_instance_of Zugpferd::Model::BuyerAddress, billing_document.buyer.postal_address
    assert_instance_of Zugpferd::Model::DeliverToAddress, billing_document.delivery.deliver_to_address
    assert_instance_of Zugpferd::Model::PaymentInstructions, billing_document.payment_instructions
    assert_equal "14 days net", billing_document.payment_terms
    assert_equal ["RE-0", Date.new(2024, 5, 15)],
      [billing_document.preceding_invoices.first.number, billing_document.preceding_invoices.first.issue_date]
    assert_instance_of Zugpferd::Model::AdditionalDocument, billing_document.additional_documents.first
  end

  def test_documents_with_the_same_values_are_equal
    first = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) }
    second = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) }

    assert_equal first, second
    refute_equal first, second.with(payment_terms: "14 days net")
  end

  def test_refuses_a_document_without_lines
    error = assert_raises(Zugpferd::BusinessRuleError) { outgoing_document }

    assert_equal ["BR-16"], error.rules
  end

  def test_refuses_a_paid_amount_with_a_third_decimal
    error = assert_raises(Zugpferd::BusinessRuleError) do
      outgoing_document(prepaid_amount: "0.001") { |invoice| invoice.line(**sample_line("1", "1.00"), vat_category: STANDARD) }
    end

    assert_equal ["BR-DEC-16"], error.rules
  end

  def test_hands_the_derived_values_to_the_billing_document
    billing_document = outgoing_document(currency_code: "USD") do |invoice|
      invoice.invoicing_period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) do |line|
        line.period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      end
    end.to_billing_document

    assert_instance_of Zugpferd::Model::Invoice, billing_document
    assert_equal "USD", billing_document.currency_code
    assert_equal [Date.new(2024, 6, 1), Date.new(2024, 6, 30)],
      [billing_document.delivery.invoicing_period.start_date, billing_document.delivery.invoicing_period.end_date]
    assert_equal BigDecimal(119), billing_document.monetary_totals.payable_amount
    assert_equal BigDecimal(19), billing_document.tax_breakdown.tax_amount

    line_item = billing_document.line_items.first
    assert_equal ["S", BigDecimal(19)], [line_item.item.tax_category, line_item.item.tax_percent]
    assert_equal [Date.new(2024, 6, 1), Date.new(2024, 6, 30)], [line_item.period_start_date, line_item.period_end_date]
  end

  def test_takes_the_unit_of_the_price_base_quantity_from_the_line
    with_base_quantity = Builder::Line.new(**sample_line("1", "10.00"), net_price: "100.00", vat_category: STANDARD,
      price_base_quantity: 10)
    without = Builder::Line.new(**sample_line("2", "1.00"), vat_category: STANDARD)

    assert_equal [BigDecimal(10), "C62"],
      [with_base_quantity.to_line_item.price.base_quantity, with_base_quantity.to_line_item.price.base_quantity_unit_code]
    assert_nil without.to_line_item.price.base_quantity_unit_code
  end

  def test_builds_the_billing_document_class_of_the_type_code
    document = outgoing_document(type_code: "381") { |invoice| invoice.line(**sample_line("1", "1.00"), vat_category: STANDARD) }

    assert_instance_of Zugpferd::Model::CreditNote, document.to_billing_document
  end

  def test_the_writers_take_the_document_itself
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) }

    assert_equal Zugpferd::UBL::Writer.new.write(document.to_billing_document), Zugpferd::UBL::Writer.new.write(document)
    assert_equal Zugpferd::CII::Writer.new.write(document.to_billing_document), Zugpferd::CII::Writer.new.write(document)
  end

  def test_lines_with_the_same_values_are_equal
    first = Builder::Line.new(**sample_line("1", "100.00"), vat_category: STANDARD)
    second = Builder::Line.new(**sample_line("1", "100"), vat_category: VatCategory.new(code: "S", rate: "19.0"))

    assert_equal first, second
    refute_equal first, first.with(net_amount: "99.99")
  end

  def test_a_copy_of_the_document_keeps_its_derived_values
    invoice = outgoing_document { |builder| builder.line(**sample_line("1", "100.00"), vat_category: STANDARD) }
    credit_note = invoice.with(number: "GS-1", type_code: "381")

    assert_equal %w[GS-1 381], [credit_note.number, credit_note.type_code]
    assert_equal invoice.amount_due, credit_note.amount_due
    assert_instance_of Zugpferd::Model::CreditNote, credit_note.to_billing_document
  end

  def test_a_copy_of_the_document_is_checked_again
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD) }

    assert_equal ["BR-16"], assert_raises(Zugpferd::BusinessRuleError) { document.with(lines: []) }.rules
    assert_equal ["BR-DEC-16"], assert_raises(Zugpferd::BusinessRuleError) { document.with(prepaid_amount: "0.001") }.rules
  end

  def test_pattern_matching_reaches_into_the_lines
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
      invoice.line(**sample_line("2", "50.00"), vat_category: VatCategory.exempt(reason_code: "VATEX-EU-132"))
    end

    exempt_line = (document in {lines: [*, {vat_category: {code: "E", exemption_reason_code: "VATEX-EU-132"}}, *]})
    not_subject_line = (document in {lines: [*, {vat_category: {code: "O"}}, *]})

    assert exempt_line
    refute not_subject_line
  end

  private

  def breakdown(document)
    document.vat_breakdown.map do |subtotal|
      [subtotal.category_code, subtotal.percent, subtotal.taxable_amount, subtotal.tax_amount]
        .map { |value| value.is_a?(BigDecimal) ? value.to_s("F").delete_suffix(".0") : value }
    end
  end
end
