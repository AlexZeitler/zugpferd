require "test_helper"

class CIIReaderTest < Minitest::Test
  include XmlHelper
  include Zugpferd::Model
  include SampleInvoice
  include DecimalReadingTests
  include DateReadingTests
  include ChargeIndicatorReadingTests
  include Base64ReadingTests
  include ModelComparison
  include DocumentReadingTests

  FIXTURES = [File.expand_path("../../fixtures/cii/invoice.xml", __dir__)].freeze
  NAMESPACES = CII_NS

  SETTLEMENT = "//ram:ApplicableHeaderTradeSettlement"
  TOTALS = "#{SETTLEMENT}/ram:SpecifiedTradeSettlementHeaderMonetarySummation"
  TAX = "#{SETTLEMENT}/ram:ApplicableTradeTax"
  LINE = "//ram:IncludedSupplyChainTradeLineItem"
  PRICE = "#{LINE}/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice"
  ALLOWANCE = "#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge[ram:ChargeIndicator/udt:Indicator='false']"
  CHARGE = "#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge[ram:ChargeIndicator/udt:Indicator='true']"

  DECIMAL_PATHS = {
    "BT-106" => "#{TOTALS}/ram:LineTotalAmount",
    "BT-107" => "#{TOTALS}/ram:AllowanceTotalAmount",
    "BT-108" => "#{TOTALS}/ram:ChargeTotalAmount",
    "BT-109" => "#{TOTALS}/ram:TaxBasisTotalAmount",
    "BT-110" => "#{TOTALS}/ram:TaxTotalAmount[@currencyID='EUR']",
    "BT-111" => "#{TOTALS}/ram:TaxTotalAmount[@currencyID='GBP']",
    "BT-112" => "#{TOTALS}/ram:GrandTotalAmount",
    "BT-113" => "#{TOTALS}/ram:TotalPrepaidAmount",
    "BT-114" => "#{TOTALS}/ram:RoundingAmount",
    "BT-115" => "#{TOTALS}/ram:DuePayableAmount",
    "BT-116" => "#{TAX}/ram:BasisAmount",
    "BT-117" => "#{TAX}/ram:CalculatedAmount",
    "BT-119" => "#{TAX}/ram:RateApplicablePercent",
    "BT-129" => "#{LINE}/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity",
    "BT-131" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount",
    "BT-146" => "#{PRICE}/ram:ChargeAmount",
    "BT-149" => "#{PRICE}/ram:BasisQuantity",
    "BT-152" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:RateApplicablePercent",
    "BT-92" => "#{ALLOWANCE}/ram:ActualAmount",
    "BT-93" => "#{ALLOWANCE}/ram:BasisAmount",
    "BT-94" => "#{ALLOWANCE}/ram:CalculationPercent",
    "BT-96" => "#{ALLOWANCE}/ram:CategoryTradeTax/ram:RateApplicablePercent",
    "BT-99" => "#{CHARGE}/ram:ActualAmount",
    "BT-100" => "#{CHARGE}/ram:BasisAmount",
    "BT-101" => "#{CHARGE}/ram:CalculationPercent",
    "BT-103" => "#{CHARGE}/ram:CategoryTradeTax/ram:RateApplicablePercent",
  }.freeze

  CHARGE_INDICATOR_PATH =
    "(#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge)[2]/ram:ChargeIndicator/udt:Indicator"

  REQUIRED_AMOUNT_PATH = "#{TOTALS}/ram:DuePayableAmount"

  ATTACHMENT_PATH =
    "//ram:ApplicableHeaderTradeAgreement/ram:AdditionalReferencedDocument/ram:AttachmentBinaryObject"

  # BT-110 may be missing in CII, see the tests on MissingTaxTotalError
  REQUIRED_DECIMALS = %w[
    BT-106 BT-109 BT-112 BT-115 BT-116 BT-117 BT-129 BT-131 BT-146 BT-92 BT-99
  ].freeze

  DATE_PATHS = {
    "BT-2" => "/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString",
    "BT-9" => "#{SETTLEMENT}/ram:SpecifiedTradePaymentTerms/ram:DueDateDateTime/udt:DateTimeString",
    "BT-26" => "#{SETTLEMENT}/ram:InvoiceReferencedDocument/ram:FormattedIssueDateTime/qdt:DateTimeString",
    "BT-72" => "//ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString",
    "BT-73" => "#{SETTLEMENT}/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString",
    "BT-74" => "#{SETTLEMENT}/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString",
    "BT-134" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString",
    "BT-135" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString",
  }.freeze

  VALID_DATES = {
    "20160404" => Date.new(2016, 4, 4),
    " 20160404\n" => Date.new(2016, 4, 4),
    "20160229" => Date.new(2016, 2, 29),
    "15821010" => Date.new(1582, 10, 10, Date::GREGORIAN),
    "00010101" => Date.new(1, 1, 1, Date::GREGORIAN),
  }.freeze

  # Date.strptime with "%Y%m%d" read "2016044" and "20160404abc"
  INVALID_DATES = [
    "2016044", "20160404abc", "2016-04-04", "20160230", "20150229", "20161301",
    "201604041", "1604", "",
    "15000229", "00000101", "١٢٣٤٠٤٠٤"
  ].freeze

  def test_rejects_a_date_format_other_than_102
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_date)
    doc = parse_xml(xml)
    doc.at_xpath(DATE_PATHS["BT-2"], CII_NS)["format"] = "610"
    error = assert_raises(Zugpferd::InvalidValueError) { read(doc.to_xml) }

    assert_equal "BT-2", error.business_term
    assert_includes error.message, "610"
  end

  def test_error_message_shortens_the_date_format
    doc = parse_xml(Zugpferd::CII::Writer.new.write(invoice_with_every_date))
    doc.at_xpath(DATE_PATHS["BT-2"], CII_NS)["format"] = "9" * 1_000_000
    error = assert_raises(Zugpferd::InvalidValueError) { read(doc.to_xml) }

    assert_includes error.message, "BT-2"
    assert_operator error.message.length, :<, 200
  end

  def test_reads_a_date_without_format_as_102
    doc = parse_xml(Zugpferd::CII::Writer.new.write(invoice_with_every_date))
    doc.at_xpath(DATE_PATHS["BT-2"], CII_NS).remove_attribute("format")

    assert_equal Date.new(2024, 1, 15), read(doc.to_xml).issue_date
  end

  def test_reads_tax_total_when_present
    xml = Zugpferd::CII::Writer.new.write(invoice_with(subtotal("S", "19.00")))
    breakdown = read(xml).tax_breakdown

    assert_equal BigDecimal("19"), breakdown.tax_amount
    assert_equal "SEK", breakdown.currency_code
  end

  def test_sets_zero_when_tax_total_is_missing_and_breakdown_sums_to_zero
    breakdown = read(without_tax_total(invoice_with(subtotal("O", "0")))).tax_breakdown

    assert_equal BigDecimal("0"), breakdown.tax_amount
  end

  def test_sets_zero_for_several_breakdown_entries_summing_to_zero
    invoice = invoice_with(subtotal("O", "0"), subtotal("E", "0.00"))
    breakdown = read(without_tax_total(invoice)).tax_breakdown

    assert_equal BigDecimal("0"), breakdown.tax_amount
    assert_equal %w[O E], breakdown.subtotals.map(&:category_code)
  end

  def test_takes_currency_from_invoice_when_tax_total_is_missing
    breakdown = read(without_tax_total(invoice_with(subtotal("O", "0")))).tax_breakdown

    assert_equal "SEK", breakdown.currency_code
    assert_equal %w[SEK], breakdown.subtotals.map(&:currency_code)
  end

  def test_raises_when_tax_total_is_missing_and_total_includes_vat
    invoice = invoice_with(subtotal("S", "19.00"), tax_inclusive_amount: "119.00")
    error = assert_raises(Zugpferd::CII::Reader::MissingTaxTotalError) { read(without_tax_total(invoice)) }

    assert_includes error.message, "BT-110"
    assert_includes error.message, "sums to 19.0"
  end

  def test_missing_tax_total_error_names_its_business_term
    error = assert_raises(Zugpferd::MissingValueError) { read(without_tax_total(invoice_with)) }

    assert_instance_of Zugpferd::CII::Reader::MissingTaxTotalError, error
    assert_equal "BT-110", error.business_term
  end

  def test_raises_when_tax_total_is_missing_and_total_excludes_vat
    invoice = invoice_with(subtotal("S", "19.00"), tax_inclusive_amount: "100.00")

    assert_raises(Zugpferd::CII::Reader::MissingTaxTotalError) { read(without_tax_total(invoice)) }
  end

  def test_raises_when_tax_total_is_missing_and_breakdown_sums_to_negative_amount
    invoice = invoice_with(subtotal("S", "-19.00"))

    assert_raises(Zugpferd::CII::Reader::MissingTaxTotalError) { read(without_tax_total(invoice)) }
  end

  def test_raises_when_tax_total_is_missing_and_breakdown_is_empty
    assert_raises(Zugpferd::CII::Reader::MissingTaxTotalError) { read(without_tax_total(invoice_with)) }
  end

  def test_raises_missing_tax_total_error_for_a_document
    document = Nokogiri::XML(without_tax_total(invoice_with(subtotal("S", "19.00"), tax_inclusive_amount: "119.00")))

    assert_raises(Zugpferd::CII::Reader::MissingTaxTotalError) { read(document) }
  end

  def test_missing_tax_total_error_is_a_zugpferd_error
    assert_operator Zugpferd::CII::Reader::MissingTaxTotalError, :<, Zugpferd::Error
  end

  private

  def read(xml)
    new_reader.read(xml)
  end

  def new_reader
    Zugpferd::CII::Reader.new
  end

  def new_writer
    Zugpferd::CII::Writer.new
  end

  def read_date_with(business_term, value)
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_date)
    read(replace_text(xml, DATE_PATHS.fetch(business_term), value, CII_NS))
  end

  def read_charge_indicator_with(value)
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_decimal)
    read(replace_text(xml, CHARGE_INDICATOR_PATH, value, CII_NS))
  end

  def read_without_charge_indicator
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_decimal)
    read(remove_element(xml, CHARGE_INDICATOR_PATH, CII_NS))
  end

  def read_attachment_with(value)
    xml = Zugpferd::CII::Writer.new.write(invoice_with_attachment)
    read(replace_text(xml, ATTACHMENT_PATH, value, CII_NS))
  end

  def read_with_child_element(invoice, xpath)
    xml = Zugpferd::CII::Writer.new.write(invoice)
    read(append_child_element(xml, xpath, CII_NS))
  end

  def read_without(business_term)
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_decimal)
    read(remove_element(xml, DECIMAL_PATHS.fetch(business_term), CII_NS))
  end

  def read_with(business_term, value)
    xml = Zugpferd::CII::Writer.new.write(invoice_with_every_decimal)
    read(replace_text(xml, DECIMAL_PATHS.fetch(business_term), value, CII_NS))
  end

  def without_tax_total(invoice)
    doc = parse_xml(Zugpferd::CII::Writer.new.write(invoice))
    doc.at_xpath("//ram:TaxTotalAmount", CII_NS).remove
    doc.to_xml
  end

  def subtotal(category_code, tax_amount)
    TaxSubtotal.new(taxable_amount: "100.00", tax_amount: tax_amount, category_code: category_code, currency_code: "SEK")
  end

  def invoice_with(*subtotals, tax_inclusive_amount: "100.00")
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15), currency_code: "SEK")
    invoice.tax_breakdown = TaxBreakdown.new(tax_amount: subtotals.sum(BigDecimal("0"), &:tax_amount), currency_code: "SEK")
    invoice.tax_breakdown.subtotals = subtotals
    invoice.monetary_totals = MonetaryTotals.new(
      line_extension_amount: "100.00", tax_exclusive_amount: "100.00",
      tax_inclusive_amount: tax_inclusive_amount, payable_amount: tax_inclusive_amount
    )
    invoice
  end
end
