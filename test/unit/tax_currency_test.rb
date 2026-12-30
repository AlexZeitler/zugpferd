require "test_helper"

# An invoice with a VAT accounting currency (BT-6) has two VAT totals:
# BT-110 in the document currency (BT-5) and BT-111 in BT-6. Their order
# in the XML is not fixed.
class TaxCurrencyTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include ValidatorHelper

  UBL_TAX_TOTALS = "/ubl:Invoice/cac:TaxTotal"
  CII_TAX_TOTALS = "//ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount"

  # UBL

  def test_ubl_reads_both_totals_with_bt110_first
    assert_both_totals ubl_read(ubl_xml)
  end

  def test_ubl_reads_both_totals_with_bt111_first
    assert_both_totals ubl_read(swap_tax_totals(ubl_xml, UBL_TAX_TOTALS, UBL_NS))
  end

  def test_ubl_reads_both_totals_of_a_credit_note
    credit_note = build_sample_credit_note
    credit_note.tax_currency_code = "GBP"
    credit_note.tax_breakdown.tax_amount_in_tax_currency = BigDecimal("16.50")
    doc = ubl_read(Zugpferd::UBL::Writer.new.write(credit_note))

    assert_instance_of Zugpferd::Model::CreditNote, doc
    assert_equal "GBP", doc.tax_currency_code
    assert_equal BigDecimal(19), doc.tax_breakdown.tax_amount
    assert_equal BigDecimal("16.5"), doc.tax_breakdown.tax_amount_in_tax_currency
  end

  def test_ubl_without_tax_currency_reads_one_total
    doc = ubl_read(Zugpferd::UBL::Writer.new.write(build_sample_invoice))

    assert_nil doc.tax_currency_code
    assert_equal BigDecimal(19), doc.tax_breakdown.tax_amount
    assert_nil doc.tax_breakdown.tax_amount_in_tax_currency
  end

  def test_ubl_does_not_take_bt111_for_a_missing_bt110
    doc = parse_xml(ubl_xml)
    doc.at_xpath("#{UBL_TAX_TOTALS}[cbc:TaxAmount/@currencyID='EUR']", UBL_NS).remove
    breakdown = ubl_read(doc.to_xml).tax_breakdown

    assert_nil breakdown.tax_amount
    refute_nil breakdown.tax_amount_in_tax_currency
  end

  def test_ubl_reads_both_totals_in_the_same_currency
    [ubl_xml_in_eur, swap_tax_totals(ubl_xml_in_eur, UBL_TAX_TOTALS, UBL_NS)].each do |xml|
      breakdown = ubl_read(xml).tax_breakdown

      assert_equal BigDecimal(19), breakdown.tax_amount
      assert_equal BigDecimal("16.5"), breakdown.tax_amount_in_tax_currency
    end
  end

  def test_ubl_reads_a_single_total_without_breakdown_in_the_same_currency
    doc = parse_xml(ubl_xml_in_eur)
    doc.at_xpath("#{UBL_TAX_TOTALS}[2]", UBL_NS).remove
    doc.xpath("#{UBL_TAX_TOTALS}/cac:TaxSubtotal", UBL_NS).remove

    assert_equal BigDecimal(19), ubl_read(doc.to_xml).tax_breakdown.tax_amount
  end

  def test_ubl_reads_bt110_without_currency_after_bt111
    doc = parse_xml(swap_tax_totals(ubl_xml, UBL_TAX_TOTALS, UBL_NS))
    doc.at_xpath("#{UBL_TAX_TOTALS}/cbc:TaxAmount[@currencyID='EUR']", UBL_NS).remove_attribute("currencyID")
    breakdown = ubl_read(doc.to_xml).tax_breakdown

    assert_equal BigDecimal(19), breakdown.tax_amount
    assert_equal BigDecimal("16.5"), breakdown.tax_amount_in_tax_currency
  end

  def test_ubl_rejects_an_invalid_bt111
    doc = parse_xml(ubl_xml)
    doc.at_xpath("#{UBL_TAX_TOTALS}/cbc:TaxAmount[@currencyID='GBP']", UBL_NS).content = "1e3"
    error = assert_raises(Zugpferd::InvalidValueError) { ubl_read(doc.to_xml) }

    assert_equal "BT-111", error.business_term
  end

  def test_ubl_writes_tax_currency_and_second_total
    xml = parse_xml(ubl_xml)

    assert_equal "GBP", xpath_text(xml, "/ubl:Invoice/cbc:TaxCurrencyCode")
    assert_equal [%w[19 EUR], ["16.5", "GBP"]],
      xml.xpath("#{UBL_TAX_TOTALS}/cbc:TaxAmount", UBL_NS).map { |n| [n.text, n["currencyID"]] }
    assert_empty xml.xpath("#{UBL_TAX_TOTALS}[2]/cac:TaxSubtotal", UBL_NS)
  end

  def test_ubl_output_with_tax_currency_matches_the_xsd
    assert_matches_xsd ubl_xml, :ubl_invoice
  end

  def test_ubl_writes_no_second_total_without_tax_currency
    invoice = invoice_with_tax_currency
    invoice.tax_currency_code = nil
    xml = parse_xml(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal 1, xml.xpath(UBL_TAX_TOTALS, UBL_NS).size
  end

  # CII

  def test_cii_reads_both_totals_with_bt110_first
    assert_both_totals cii_read(cii_xml)
  end

  def test_cii_reads_both_totals_with_bt111_first
    assert_both_totals cii_read(swap_tax_totals(cii_xml, CII_TAX_TOTALS, CII_NS))
  end

  def test_cii_without_tax_currency_reads_one_total
    doc = cii_read(Zugpferd::CII::Writer.new.write(build_sample_invoice))

    assert_nil doc.tax_currency_code
    assert_equal BigDecimal(19), doc.tax_breakdown.tax_amount
    assert_nil doc.tax_breakdown.tax_amount_in_tax_currency
  end

  def test_cii_does_not_take_bt111_for_a_missing_bt110
    doc = parse_xml(cii_xml)
    doc.at_xpath("#{CII_TAX_TOTALS}[@currencyID='EUR']", CII_NS).remove

    breakdown = cii_read(doc.to_xml).tax_breakdown

    assert_nil breakdown.tax_amount
    refute_nil breakdown.tax_amount_in_tax_currency
  end

  def test_cii_rejects_an_invalid_bt111
    doc = parse_xml(cii_xml)
    doc.at_xpath("#{CII_TAX_TOTALS}[@currencyID='GBP']", CII_NS).content = "1e3"
    error = assert_raises(Zugpferd::InvalidValueError) { cii_read(doc.to_xml) }

    assert_equal "BT-111", error.business_term
  end

  def test_cii_writes_tax_currency_and_second_total
    xml = parse_xml(cii_xml)

    assert_equal "GBP", xpath_text(xml, "//ram:ApplicableHeaderTradeSettlement/ram:TaxCurrencyCode", CII_NS)
    assert_equal [%w[19 EUR], ["16.5", "GBP"]],
      xml.xpath(CII_TAX_TOTALS, CII_NS).map { |n| [n.text, n["currencyID"]] }
  end

  def test_cii_output_with_tax_currency_matches_the_xsd
    assert_matches_xsd cii_xml, :cii
  end

  private

  def invoice_with_tax_currency
    invoice = build_sample_invoice
    invoice.tax_currency_code = "GBP"
    invoice.tax_breakdown.tax_amount_in_tax_currency = BigDecimal("16.50")
    invoice
  end

  def ubl_xml
    Zugpferd::UBL::Writer.new.write(invoice_with_tax_currency)
  end

  # BT-6 equal to BT-5, so both totals are in EUR
  def ubl_xml_in_eur
    invoice = invoice_with_tax_currency
    invoice.tax_currency_code = "EUR"
    Zugpferd::UBL::Writer.new.write(invoice)
  end

  def cii_xml
    Zugpferd::CII::Writer.new.write(invoice_with_tax_currency)
  end

  def ubl_read(xml)
    Zugpferd::UBL::Reader.new.read(xml)
  end

  def cii_read(xml)
    Zugpferd::CII::Reader.new.read(xml)
  end

  # Moves the second of the two elements at +xpath+ in front of the first
  def swap_tax_totals(xml, xpath, namespaces)
    doc = parse_xml(xml)
    first, second = doc.xpath(xpath, namespaces).to_a
    first.add_previous_sibling(second)
    assert_same second, doc.at_xpath(xpath, namespaces)
    doc.to_xml
  end

  def assert_both_totals(doc)
    breakdown = doc.tax_breakdown

    assert_equal "GBP", doc.tax_currency_code
    assert_equal BigDecimal(19), breakdown.tax_amount
    assert_equal "EUR", breakdown.currency_code
    assert_equal BigDecimal("16.5"), breakdown.tax_amount_in_tax_currency
    assert_equal %w[S], breakdown.subtotals.map(&:category_code)
    assert_equal %w[EUR], breakdown.subtotals.map(&:currency_code)
  end

  def assert_matches_xsd(xml, schema_key)
    skip "Schemas not available, run bin/setup-schemas" unless Dir.exist?(schemas_path)

    errors = schema_validator.validate(xml, schema_key:)
    assert_empty errors, errors.map { |e| " #{e}" }.join("\n")
  end
end
