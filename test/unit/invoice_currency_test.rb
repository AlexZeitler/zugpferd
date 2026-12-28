require "test_helper"

# Every amount is in the invoice currency (BT-5), except the VAT total in
# the VAT accounting currency (BT-111), which is in BT-6. A model without a
# currency of its own takes BT-5 from the document, so a currency changed
# there reaches every amount. A currency the model states, as a reader found
# it, is written as it is where the syntax has a place for it.
class InvoiceCurrencyTest < Minitest::Test
  include XmlHelper
  include SampleInvoice

  def test_ubl_writes_every_amount_in_the_invoice_currency
    doc = parse_xml(Zugpferd::UBL::Writer.new.write(sample_in_usd))
    currencies = doc.xpath("//@currencyID").map(&:value)

    assert_operator currencies.size, :>=, 10
    assert_equal %w[USD], currencies.uniq
  end

  def test_cii_writes_the_vat_total_in_the_invoice_currency
    doc = parse_xml(Zugpferd::CII::Writer.new.write(sample_in_usd))
    tax_total = doc.at_xpath("//ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount", CII_NS)

    assert_equal "USD", tax_total["currencyID"]
  end

  def test_writes_bt111_in_the_vat_accounting_currency
    invoice = sample_in_usd
    invoice.tax_currency_code = "EUR"
    invoice.tax_breakdown.tax_amount_in_tax_currency = "17.50"
    ubl = parse_xml(Zugpferd::UBL::Writer.new.write(invoice)).xpath("/ubl:Invoice/cac:TaxTotal/cbc:TaxAmount", UBL_NS)
    cii = parse_xml(Zugpferd::CII::Writer.new.write(invoice))
            .xpath("//ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount", CII_NS)

    [ubl, cii].each do |tax_totals|
      assert_equal [%w[USD 19], %w[EUR 17.5]], tax_totals.map { |total| [total["currencyID"], total.text] }
    end
  end

  def test_ubl_writes_a_currency_the_model_states
    invoice = sample_in_usd
    invoice.tax_breakdown.subtotals.first.currency_code = "EUR"
    invoice.allowance_charges.first.currency_code = "EUR"
    doc = parse_xml(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal %w[EUR EUR], doc.xpath("//cac:TaxSubtotal/cbc:*/@currencyID", UBL_NS).map(&:value)
    assert_equal %w[EUR EUR], doc.xpath("/ubl:Invoice/cac:AllowanceCharge/cbc:*/@currencyID", UBL_NS).map(&:value)
    assert_equal "USD", doc.at_xpath("/ubl:Invoice/cac:TaxTotal/cbc:TaxAmount", UBL_NS)["currencyID"]
  end

  def test_ubl_reader_keeps_a_currency_the_document_states
    invoice = sample_in_usd
    invoice.tax_breakdown.subtotals.first.currency_code = "EUR"
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal "USD", read.currency_code
    assert_equal %w[EUR], read.tax_breakdown.subtotals.map(&:currency_code)
  end

  def test_cii_refuses_a_breakdown_entry_in_another_currency
    invoice = sample_in_usd
    invoice.tax_breakdown.subtotals.first.currency_code = "EUR"
    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::CII::Writer.new.write(invoice) }

    assert_equal "BG-23", error.business_term
    assert_equal ["convert the amount to USD", "write UBL"], error.ways_out
  end

  def test_cii_refuses_an_allowance_in_another_currency
    invoice = sample_in_usd
    invoice.allowance_charges.first.currency_code = "EUR"
    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::CII::Writer.new.write(invoice) }

    assert_equal "BG-20/BG-21", error.business_term
  end

  def test_cii_writes_a_currency_the_model_states_if_it_is_the_invoice_currency
    invoice = sample_in_usd
    invoice.tax_breakdown.subtotals.first.currency_code = "USD"
    invoice.allowance_charges.first.currency_code = "USD"

    assert Zugpferd::CII::Writer.new.write(invoice)
  end

  private

  # The sample, its currency changed after it was built, with a document
  # level allowance
  def sample_in_usd
    invoice = build_sample_invoice
    invoice.currency_code = "USD"
    invoice.allowance_charges << Zugpferd::Model::AllowanceCharge.new(
      charge_indicator: false, amount: "0", base_amount: "100", reason: "Discount",
      tax_category_code: "S", tax_percent: "19"
    )
    invoice
  end
end
