require "test_helper"

# BillingDocument.build gives the parties, lines, allowances and charges in
# nested blocks. It builds the same document as BillingDocument.new, and a
# wrong value fails where it is given in the block.
class OutgoingBillingDocumentBuilderTest < Minitest::Test
  include OutgoingSample

  Outgoing = Zugpferd::Outgoing
  STANDARD = VatCategory.standard(19)

  def test_builds_the_same_document_as_new
    built = outgoing_document(prepaid_amount: "50.00") do |invoice|
      invoice.line(**sample_line("1", "900.00"), net_price: "1000.00", vat_category: STANDARD) do |line|
        line.allowance(amount: "100.00", base_amount: "1000.00", percentage: 10, reason: "Discount")
        line.period(start_date: Date.new(2024, 6, 1))
      end
      invoice.charge(amount: "4.99", vat_category: STANDARD, reason: "Freight")
    end

    by_new = Outgoing::BillingDocument.new(
      number: built.number, issue_date: built.issue_date, due_date: built.due_date,
      specification_identifier: built.specification_identifier, business_process_type: built.business_process_type, buyer_reference: built.buyer_reference,
      seller: built.seller, buyer: built.buyer, payment_instructions: built.payment_instructions,
      prepaid_amount: "50.00",
      lines: [Outgoing::Line.new(
        **sample_line("1", "900.00"), net_price: "1000.00", vat_category: STANDARD,
        period: Outgoing::InvoiceLinePeriod.new(start_date: Date.new(2024, 6, 1)),
        allowance_charges: [Outgoing::LineAllowanceCharge.new(
          charge: false, amount: "100.00", base_amount: "1000.00", percentage: 10, reason: "Discount"
        )]
      )],
      allowance_charges: [Outgoing::AllowanceCharge.new(charge: true, amount: "4.99", vat_category: STANDARD, reason: "Freight")]
    )

    assert_equal Zugpferd::UBL::Writer.new.write(by_new), Zugpferd::UBL::Writer.new.write(built)
  end

  def test_takes_the_optional_attributes_of_a_line_in_its_block
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "12.00"), net_price: "10.00", vat_category: STANDARD) do |line|
        line.note = "Delivered on time"
        line.item_description = "Stainless steel"
        line.charge(amount: "2.00", reason: "Packaging")
      end
    end
    line = document.lines.first

    assert_equal ["Delivered on time", "Stainless steel"], [line.note, line.item_description]
    assert_equal [true], line.allowance_charges.map(&:charge)
  end

  def test_gives_the_address_and_contact_inside_the_party
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD) }

    assert_equal %w[DE Berlin], [document.seller.postal_address.country_code, document.seller.postal_address.city_name]
    assert_equal "seller@example.com", document.seller.contact.email
    assert_equal Outgoing::Identifier.new(value: "seller@example.com", scheme: "EM"), document.seller.electronic_address
    assert_equal "Munich", document.buyer.postal_address.city_name
  end

  def test_gives_the_identifiers_inside_the_party
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
        seller.postal_address(country_code: "DE")
        seller.identifier(value: "4000001123452", scheme: "0088")
        seller.identifier(value: "SELLER-1")
      end
      invoice.buyer(name: "Buyer AG") do |buyer|
        buyer.postal_address(country_code: "DE")
        buyer.identifier(value: "4000001987658", scheme: "0088")
      end
    end

    assert_equal [%w[4000001123452 0088], ["SELLER-1", nil]], document.seller.identifiers.map { |identifier| [identifier.value, identifier.scheme] }
    assert_equal "4000001987658", document.buyer.identifier.value
  end

  def test_checks_the_party_when_its_block_ends
    error = assert_raises(Zugpferd::BusinessRuleError) do
      outgoing_document do |invoice|
        invoice.seller(name: "Seller GmbH") { |seller| seller.postal_address(country_code: "DE") }
      end
    end

    assert_equal ["BR-CO-26"], error.rules
    assert(error.backtrace.any? { |frame| frame.include?("billing_document_builder_test.rb") })
  end

  def test_takes_the_vat_amount_of_a_category
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
      invoice.vat_amount(STANDARD, "19.01")
    end

    assert_equal({STANDARD => BigDecimal("19.01")}, document.vat_amounts)
    assert_equal BigDecimal("19.01"), document.vat_total
  end

  def test_takes_the_references_and_addresses
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      invoice.preceding_invoice(number: "RE-0", issue_date: Date.new(2024, 5, 15))
      invoice.additional_document(id: "TIMESHEET-1", description: "Timesheet")
      invoice.deliver_to_address(country_code: "AT", city_name: "Vienna")
    end

    assert_equal %w[RE-0], document.preceding_invoices.map(&:number)
    assert_equal %w[TIMESHEET-1], document.additional_documents.map(&:id)
    assert_equal "AT", document.deliver_to_address.country_code
    assert_equal "58", document.payment_instructions.payment_means_code
    assert_instance_of Outgoing::PrecedingInvoice, document.preceding_invoices.first
    assert_instance_of Outgoing::DeliverToAddress, document.deliver_to_address
  end

  # BG-1 is 0..n
  def test_takes_every_note_with_its_subject_code
    document = outgoing_document do |invoice|
      invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      invoice.note(content: "Thank you for your order", subject_code: "AAI")
      invoice.note(content: "Delivered in two parts")
    end

    assert_equal [["AAI", "Thank you for your order"], [nil, "Delivered in two parts"]],
      document.to_billing_document.notes.map { |note| [note.subject_code, note.content] }
    assert_instance_of Outgoing::InvoiceNote, document.notes.first
  end

  def test_fails_where_a_wrong_value_is_given
    error = assert_raises(Zugpferd::BusinessRuleError) do
      outgoing_document do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD) do |line|
          line.allowance(amount: "0.005", reason: "Discount")
        end
      end
    end

    assert_equal ["BR-DEC-24"], error.rules
    assert(error.backtrace.any? { |frame| frame.include?("billing_document_builder_test.rb") })
  end

  def test_returns_a_frozen_document_with_the_defaults
    document = outgoing_document { |invoice| invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD) }

    assert document.frozen?
    assert_equal %w[380 EUR], [document.type_code, document.currency_code]
  end

  def test_returns_what_it_adds
    outgoing_document do |invoice|
      line = invoice.line(**sample_line("1", "1.00"), vat_category: invoice.vat_category("S", 19))

      assert_instance_of Outgoing::Line, line
      assert_equal STANDARD, line.vat_category
      assert_instance_of Outgoing::AllowanceCharge, invoice.charge(amount: "1.00", vat_category: STANDARD, reason: "x")
    end
  end
end
