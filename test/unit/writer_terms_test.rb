require "test_helper"

# How the writers write the business terms of #91, #92, #103 to #110 and the
# credit transfers (BG-17) where the syntaxes differ, and what they refuse.
# The roundtrip tests read and write every file of the XRechnung test suite.
class WriterTermsTest < Minitest::Test
  include SampleInvoice
  include XmlHelper
  include Zugpferd::Model

  def test_ubl_writes_the_creditor_identifier_at_the_payee_where_there_is_one
    invoice = with_creditor_identifier(build_sample_invoice)
    seller = "/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyIdentification/cbc:ID[@schemeID='SEPA']"
    payee = "/ubl:Invoice/cac:PayeeParty/cac:PartyIdentification/cbc:ID[@schemeID='SEPA']"

    assert_equal ["DE98ZZZ09999999999", nil], [ubl_text(invoice, seller), ubl_text(invoice, payee)]

    invoice.payee = Payee.new(name: "Factoring AG")
    assert_equal [nil, "DE98ZZZ09999999999"], [ubl_text(invoice, seller), ubl_text(invoice, payee)]
    assert_equal "DE98ZZZ09999999999", roundtrip(Zugpferd::UBL, invoice).payment_instructions.direct_debit.creditor_reference_id
  end

  def test_ubl_refuses_a_payee_identifier_with_the_scheme_sepa
    invoice = build_sample_invoice
    invoice.payee = Payee.new(name: "Factoring AG", identifier: Identifier.new(value: "DE98ZZZ09999999999", scheme: "SEPA"))

    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::UBL::Writer.new.write(invoice) }
    assert_equal "BT-60", error.business_term
  end

  def test_cii_refuses_the_vat_point_date_and_its_code_without_a_vat_breakdown
    invoice = build_sample_invoice
    invoice.tax_breakdown = nil
    invoice.tax_point_date = Date.new(2024, 1, 10)
    invoice.tax_point_date_code = "3"

    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::CII::Writer.new.write(invoice) }
    assert_equal "BT-7 and BT-8", error.business_term
  end

  def test_cii_refuses_a_price_discount_without_a_gross_price
    invoice = build_sample_invoice
    invoice.line_items.first.price.discount_amount = "5"

    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::CII::Writer.new.write(invoice) }
    assert_equal "BT-147", error.business_term
    assert Zugpferd::UBL::Writer.new.write(invoice)
  end

  # BT-8 is "3", "35" or "432" (UNTDID 2005) in the model and UBL, and "5",
  # "29" or "72" (UNTDID 2475) in CII. CII has a place at each VAT breakdown
  # entry; CII-SR-461 allows one VAT point date, CII-SR-462 one distinct code
  def test_cii_writes_the_vat_point_date_once_and_its_code_of_untdid_2475_in_each_entry
    invoice = with_second_vat_rate(build_sample_invoice)
    invoice.tax_point_date = Date.new(2024, 1, 10)
    doc = cii(invoice)

    assert_equal ["20240110"], doc.xpath("//ram:ApplicableTradeTax/ram:TaxPointDate/udt:DateString", CII_NS).map(&:text)

    invoice.tax_point_date = nil
    {"3" => "5", "35" => "29", "432" => "72"}.each do |code, cii_code|
      invoice.tax_point_date_code = code
      written = cii(invoice).xpath("//ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax/ram:DueDateTypeCode", CII_NS)

      assert_equal [cii_code] * 2, written.map(&:text)
      assert_equal code, roundtrip(Zugpferd::CII, invoice).tax_point_date_code
    end
  end

  # BR-CO-19 of the UBL Schematron passes a cac:InvoicePeriod with only the code
  def test_ubl_writes_the_vat_point_date_code_into_an_invoice_period_without_dates
    invoice = build_sample_invoice
    invoice.tax_point_date_code = "35"
    period = ubl(invoice).at_xpath("/ubl:Invoice/cac:InvoicePeriod", UBL_NS)

    assert_equal %w[DescriptionCode], period.element_children.map(&:name)
    assert_nil roundtrip(Zugpferd::UBL, invoice).delivery
  end

  # BT-21 has no element in UBL; BR-CL-08 of the CEN Schematron reads it from
  # the start of the note
  def test_ubl_writes_the_subject_code_before_the_note
    invoice = build_sample_invoice
    invoice.notes = [InvoiceNote.new(content: "Thank you", subject_code: "AAI"), InvoiceNote.new(content: "#1 seller")]

    assert_equal ["#AAI#Thank you", "#1 seller"], ubl(invoice).xpath("/ubl:Invoice/cbc:Note", UBL_NS).map(&:text)
    assert_equal [["AAI", "Thank you"], [nil, "#1 seller"]],
      roundtrip(Zugpferd::UBL, invoice).notes.map { |note| [note.subject_code, note.content] }
  end

  # UBL-SR-46, UBL-SR-54 and UBL-SR-55 allow the payment means text, the
  # card and the mandate once; UBL-SR-47 one distinct code, UBL-SR-44 one
  # distinct remittance information
  def test_ubl_writes_a_payment_means_per_credit_transfer
    invoice = with_second_credit_transfer(build_sample_invoice)
    payment = invoice.payment_instructions
    payment.payment_means_text = "Überweisung"
    payment.payment_id = "RE-1"
    payment.direct_debit = DirectDebit.new(mandate_reference: "MANDATE-1")
    means = ubl(invoice).xpath("/ubl:Invoice/cac:PaymentMeans", UBL_NS)

    assert_equal [%w[PaymentMeansCode PaymentID PayeeFinancialAccount PaymentMandate], %w[PaymentMeansCode PaymentID PayeeFinancialAccount]],
      means.map { |node| node.element_children.map(&:name) }
    assert_equal ["Überweisung", nil], means.map { |node| node.at_xpath("cbc:PaymentMeansCode/@name", UBL_NS)&.value }
    assert_equal payment.to_h, roundtrip(Zugpferd::UBL, invoice).payment_instructions.to_h
  end

  def test_cii_writes_a_payment_means_per_credit_transfer
    invoice = with_second_credit_transfer(build_sample_invoice)
    invoice.payment_instructions.payment_means_text = "Überweisung"
    means = cii(invoice).xpath("//ram:SpecifiedTradeSettlementPaymentMeans", CII_NS)

    assert_equal [%w[TypeCode Information PayeePartyCreditorFinancialAccount PayeeSpecifiedCreditorFinancialInstitution],
      %w[TypeCode PayeePartyCreditorFinancialAccount]], means.map { |node| node.element_children.map(&:name) }
    assert_equal invoice.payment_instructions.to_h, roundtrip(Zugpferd::CII, invoice).payment_instructions.to_h
  end

  # cbc:Amount is mandatory in the allowance of the price
  def test_ubl_writes_a_gross_price_without_a_discount_with_a_discount_of_zero
    invoice = build_sample_invoice
    invoice.line_items.first.price.gross_amount = "100.00"
    allowance = ubl(invoice).at_xpath("//cac:InvoiceLine/cac:Price/cac:AllowanceCharge", UBL_NS)

    assert_equal [%w[ChargeIndicator false], %w[Amount 0], %w[BaseAmount 100]],
      allowance.element_children.map { |element| [element.name, element.text] }
  end

  # The XSD puts the VAT point date before the type code in a CreditNote, and
  # the tender or lot reference after the additional documents
  def test_ubl_writes_a_credit_note_in_the_order_of_its_schema
    credit_note = build_sample_credit_note
    credit_note.tax_point_date = Date.new(2024, 1, 10)
    credit_note.tender_or_lot_reference = "LOT-1"
    credit_note.invoiced_object_identifier = Identifier.new(value: "OK-1")
    names = ubl(credit_note).root.element_children.map(&:name)

    assert_operator names.index("TaxPointDate"), :<, names.index("CreditNoteTypeCode")
    assert_operator names.rindex("AdditionalDocumentReference"), :<, names.index("OriginatorDocumentReference")
  end

  private

  def ubl(document)
    Nokogiri::XML(Zugpferd::UBL::Writer.new.write(document))
  end

  def cii(document)
    Nokogiri::XML(Zugpferd::CII::Writer.new.write(document))
  end

  def ubl_text(document, xpath)
    ubl(document).at_xpath(xpath, UBL_NS)&.text
  end

  def roundtrip(syntax, document)
    syntax::Reader.new.read(syntax::Writer.new.write(document))
  end

  def with_creditor_identifier(invoice)
    invoice.payment_instructions.direct_debit = DirectDebit.new(creditor_reference_id: "DE98ZZZ09999999999")
    invoice
  end

  def with_second_credit_transfer(invoice)
    invoice.payment_instructions.credit_transfers << CreditTransfer.new(account_id: "DE16000000002345678901")
    invoice
  end

  def with_second_vat_rate(invoice)
    invoice.tax_breakdown.subtotals << TaxSubtotal.new(taxable_amount: "0", tax_amount: "0", category_code: "S",
      percent: BigDecimal(7))
    invoice
  end
end
