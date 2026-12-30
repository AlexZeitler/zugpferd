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
  LINE_ENTRY = "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge"
  LINE_ALLOWANCE = "#{LINE_ENTRY}[ram:ChargeIndicator/udt:Indicator='false']"
  LINE_CHARGE = "#{LINE_ENTRY}[ram:ChargeIndicator/udt:Indicator='true']"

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
    "BT-136" => "#{LINE_ALLOWANCE}/ram:ActualAmount",
    "BT-137" => "#{LINE_ALLOWANCE}/ram:BasisAmount",
    "BT-138" => "#{LINE_ALLOWANCE}/ram:CalculationPercent",
    "BT-141" => "#{LINE_CHARGE}/ram:ActualAmount",
    "BT-142" => "#{LINE_CHARGE}/ram:BasisAmount",
    "BT-143" => "#{LINE_CHARGE}/ram:CalculationPercent"
  }.freeze

  CHARGE_INDICATOR_PATH =
    "(#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge)[2]/ram:ChargeIndicator/udt:Indicator"

  REQUIRED_AMOUNT_PATH = "#{TOTALS}/ram:DuePayableAmount"

  ATTACHMENT_PATH =
    "//ram:ApplicableHeaderTradeAgreement/ram:AdditionalReferencedDocument/ram:AttachmentBinaryObject"

  # BT-110 may be missing in CII (BR-CO-15)
  REQUIRED_DECIMALS = %w[
    BT-106 BT-109 BT-112 BT-115 BT-116 BT-117 BT-129 BT-131 BT-146 BT-92 BT-99
    BT-136 BT-141
  ].freeze

  DATE_PATHS = {
    "BT-2" => "/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString",
    "BT-9" => "#{SETTLEMENT}/ram:SpecifiedTradePaymentTerms/ram:DueDateDateTime/udt:DateTimeString",
    "BT-26" => "#{SETTLEMENT}/ram:InvoiceReferencedDocument/ram:FormattedIssueDateTime/qdt:DateTimeString",
    "BT-72" => "//ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString",
    "BT-73" => "#{SETTLEMENT}/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString",
    "BT-74" => "#{SETTLEMENT}/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString",
    "BT-134" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:StartDateTime/udt:DateTimeString",
    "BT-135" => "#{LINE}/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod/ram:EndDateTime/udt:DateTimeString"
  }.freeze

  VALID_DATES = {
    "20160404" => Date.new(2016, 4, 4),
    " 20160404\n" => Date.new(2016, 4, 4),
    "20160229" => Date.new(2016, 2, 29),
    "15821010" => Date.new(1582, 10, 10, Date::GREGORIAN),
    "00010101" => Date.new(1, 1, 1, Date::GREGORIAN)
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

    assert_equal BigDecimal(19), breakdown.tax_amount
    assert_equal "SEK", breakdown.currency_code
  end

  def test_sets_zero_when_tax_total_is_missing_and_breakdown_sums_to_zero
    breakdown = read(without_tax_total(invoice_with(subtotal("O", "0")))).tax_breakdown

    assert_equal BigDecimal(0), breakdown.tax_amount
  end

  def test_sets_zero_for_several_breakdown_entries_summing_to_zero
    invoice = invoice_with(subtotal("O", "0"), subtotal("E", "0.00"))
    breakdown = read(without_tax_total(invoice)).tax_breakdown

    assert_equal BigDecimal(0), breakdown.tax_amount
    assert_equal %w[O E], breakdown.subtotals.map(&:category_code)
  end

  def test_takes_currency_from_invoice_when_tax_total_is_missing
    breakdown = read(without_tax_total(invoice_with(subtotal("O", "0")))).tax_breakdown

    assert_equal "SEK", breakdown.currency_code
    assert_equal %w[SEK], breakdown.subtotals.map(&:currency_code)
  end

  # Not 0: the VAT breakdown says otherwise, or says nothing
  def test_reads_a_missing_tax_total_as_nil_unless_the_breakdown_sums_to_zero
    [
      invoice_with(subtotal("S", "19.00"), tax_inclusive_amount: "119.00"),
      invoice_with(subtotal("S", "19.00"), tax_inclusive_amount: "100.00"),
      invoice_with(subtotal("S", "-19.00")),
      invoice_with
    ].each { |invoice| assert_nil read(without_tax_total(invoice)).tax_breakdown.tax_amount }
  end

  # BT-20 has its own element beside the payment means (BG-16)
  def test_reads_payment_terms_without_payment_means
    xml = Zugpferd::CII::Writer.new.write(invoice_with_payment_terms)
    doc = read(remove_element(xml, "#{SETTLEMENT}/ram:SpecifiedTradeSettlementPaymentMeans", CII_NS))

    assert_equal "Zahlbar in 14 Tagen", doc.payment_terms
    assert_nil doc.payment_instructions
  end

  def test_reads_payment_terms_beside_payment_means
    doc = read(Zugpferd::CII::Writer.new.write(invoice_with_payment_terms))

    assert_equal "Zahlbar in 14 Tagen", doc.payment_terms
    assert_equal "58", doc.payment_instructions.payment_means_code
  end

  def test_reads_no_payment_terms_when_the_invoice_has_none
    assert_nil read(Zugpferd::CII::Writer.new.write(build_sample_invoice)).payment_terms
  end

  def test_reads_base_quantity_from_gross_price_when_net_price_has_none
    price = read(with_gross_price(net: nil, gross: ["10", "C62"])).line_items.first.price

    assert_equal BigDecimal(10), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_reads_base_quantity_at_both_prices_when_they_are_equal_as_decimals
    price = read(with_gross_price(net: ["1", "C62"], gross: ["1.0000", "C62"])).line_items.first.price

    assert_equal BigDecimal(1), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  # XRechnung refuses both (BR-TMP-3). The one at the net price is read, the
  # other is reported, and no pair is read that is at neither price
  def test_reads_the_base_quantity_of_the_net_price_and_reports_another_one
    {
      [["100", "C62"], ["10", "C62"]] => [BigDecimal(100), "C62", "10"],
      [["500", nil], ["1", "XPP"]] => [BigDecimal(500), nil, "1"],
      [["100", "C62"], ["100.0", "XPP"]] => [BigDecimal(100), "C62", "100.0"]
    }.each do |(net, gross), (quantity, unit_code, unread)|
      reader = Zugpferd::CII::Reader.new
      price = reader.read(with_gross_price(net: net, gross: gross)).line_items.first.price

      assert_equal [quantity, unit_code], [price.base_quantity, price.base_quantity_unit_code]
      assert_equal [["BasisQuantity", unread]], reader.unread.map { |element| [element.name, element.value] }
    end
  end

  # XRechnung BR-TMP-3 allows the unit code on the gross price only
  def test_reads_unit_code_from_gross_price_when_net_price_has_none
    price = read(with_gross_price(net: ["100", nil], gross: ["100", "C62"])).line_items.first.price

    assert_equal BigDecimal(100), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_reads_base_quantity_of_net_price_when_gross_price_has_none
    price = read(with_gross_price(net: ["100", "C62"], gross: nil)).line_items.first.price

    assert_equal BigDecimal(100), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_reads_no_base_quantity_when_neither_price_has_one
    price = read(with_gross_price(net: nil, gross: nil)).line_items.first.price

    assert_nil price.base_quantity
    assert_nil price.base_quantity_unit_code
  end

  def test_rejects_invalid_base_quantity_of_gross_price
    error = assert_raises(Zugpferd::InvalidValueError) do
      read(with_gross_price(net: nil, gross: ["1e3", "C62"]))
    end

    assert_equal "BT-149", error.business_term
    assert_equal "1e3", error.value
  end

  def test_rejects_invalid_base_quantity_of_net_price_despite_valid_gross_price
    error = assert_raises(Zugpferd::InvalidValueError) do
      read(with_gross_price(net: ["1e3", "C62"], gross: ["10", "C62"]))
    end

    assert_equal "BT-149", error.business_term
  end

  def test_rejects_invalid_base_quantity_of_gross_price_despite_valid_net_price
    error = assert_raises(Zugpferd::InvalidValueError) do
      read(with_gross_price(net: ["100", "C62"], gross: ["1e3", "C62"]))
    end

    assert_equal "BT-149", error.business_term
    assert_equal "1e3", error.value
  end

  def test_reads_an_account_that_is_no_iban
    assert_equal "0123456789", read(with_creditor_account("ProprietaryID" => "0123456789")).payment_instructions.credit_transfers.first.account_id
  end

  def test_reads_the_iban_of_an_account_with_both_identifiers
    xml = with_creditor_account("IBANID" => "DE89370400440532013000", "ProprietaryID" => "0123456789")

    assert_equal "DE89370400440532013000", read(xml).payment_instructions.credit_transfers.first.account_id
  end

  def test_reads_no_account_without_an_identifier
    assert_nil read(with_creditor_account({})).payment_instructions.credit_transfers.first.account_id
  end

  # Read from the fixtures, not from what the writer wrote
  def test_reads_payment_service_provider_identifier
    self.class::FIXTURES.each do |path|
      payment = new_reader.read(File.read(path)).payment_instructions

      assert_equal "COBADEFFXXX", payment.credit_transfers.first.payment_service_provider_id, File.basename(path)
    end
  end

  def test_reads_no_payment_service_provider_identifier_when_there_is_none
    self.class::FIXTURES.each do |path|
      xml = remove_element(File.read(path), "//ram:PayeeSpecifiedCreditorFinancialInstitution", NAMESPACES)

      assert_nil new_reader.read(xml).payment_instructions.credit_transfers.first.payment_service_provider_id, File.basename(path)
    end
  end

  def test_reads_department_name_as_contact_point_for_seller_and_buyer
    xml = with_contact("SellerTradeParty", "DepartmentName" => "Buchhaltung")
    xml = with_contact("BuyerTradeParty", {"DepartmentName" => "Kreditorenbuchhaltung"}, xml)
    invoice = read(xml)

    assert_equal "Buchhaltung", invoice.seller.contact.name
    assert_equal "Kreditorenbuchhaltung", invoice.buyer.contact.name
  end

  def test_prefers_person_name_over_department_name
    xml = with_contact("SellerTradeParty", "PersonName" => "Erika Mustermann", "DepartmentName" => "Buchhaltung")

    assert_equal "Erika Mustermann", read(xml).seller.contact.name
  end

  def test_roundtrip_writes_department_contact_point_as_person_name
    xml = with_contact("SellerTradeParty", "DepartmentName" => "Buchhaltung")
    written = new_writer.write(read(xml))
    doc = parse_xml(written)

    assert_equal "Buchhaltung", doc.at_xpath("//ram:SellerTradeParty/ram:DefinedTradeContact/ram:PersonName", CII_NS)&.text
    assert_nil doc.at_xpath("//ram:SellerTradeParty/ram:DefinedTradeContact/ram:DepartmentName", CII_NS)
  end

  private

  def with_contact(party_element, fields, xml = File.read(FIXTURES.first))
    doc = parse_xml(xml)
    party = doc.at_xpath("//ram:#{party_element}", CII_NS)
    contact = party.at_xpath("ram:DefinedTradeContact", CII_NS)
    unless contact
      contact = doc.create_element("ram:DefinedTradeContact")
      party.at_xpath("ram:Name", CII_NS).add_next_sibling(contact)
    end
    contact.xpath("ram:PersonName | ram:DepartmentName", CII_NS).each(&:remove)
    fields.reverse_each do |name, value|
      el = doc.create_element("ram:#{name}")
      el.content = value
      contact.children.first ? contact.children.first.add_previous_sibling(el) : contact.add_child(el)
    end
    doc.to_xml
  end

  # The fixture with +identifiers+, element name to text, around the name of
  # the account to be paid, in the order of the schema
  def with_creditor_account(identifiers)
    doc = parse_xml(File.read(FIXTURES.first))
    account = doc.at_xpath("//ram:PayeePartyCreditorFinancialAccount", CII_NS)
    account.children.unlink
    {"IBANID" => identifiers["IBANID"], "AccountName" => "Seller Clearing",
     "ProprietaryID" => identifiers["ProprietaryID"]}.compact.each do |name, value|
      element = doc.create_element(name, value)
      element.namespace = account.namespace
      account.add_child(element)
    end
    doc.to_xml
  end

  def invoice_with_payment_terms
    build_sample_invoice.tap { |invoice| invoice.payment_terms = "Zahlbar in 14 Tagen" }
  end

  # Writes the sample invoice with a gross price before the net price of the
  # first line. +net+ and +gross+ are [base quantity, unit code] or nil for
  # no BasisQuantity; a unit code of nil leaves out the attribute
  def with_gross_price(net:, gross:)
    doc = parse_xml(Zugpferd::CII::Writer.new.write(build_sample_invoice))
    net_price = doc.at_xpath(PRICE, CII_NS)
    net_price.at_xpath("ram:BasisQuantity", CII_NS)&.remove
    net_price.add_child(basis_quantity(doc, *net)) if net

    gross_price = doc.create_element("ram:GrossPriceProductTradePrice")
    charge_amount = doc.create_element("ram:ChargeAmount")
    charge_amount.content = "120.00"
    gross_price.add_child(charge_amount)
    gross_price.add_child(basis_quantity(doc, *gross)) if gross
    net_price.add_previous_sibling(gross_price)
    doc.to_xml
  end

  def basis_quantity(doc, value, unit_code)
    element = doc.create_element("ram:BasisQuantity")
    element.content = value
    element["unitCode"] = unit_code if unit_code
    element
  end

  def read(xml)
    new_reader.read(xml)
  end

  def new_reader
    Zugpferd::CII::Reader.new
  end

  def new_writer
    Zugpferd::CII::Writer.new
  end

  # BR-03 requires it, and the readers check no rule
  def test_reads_a_missing_issue_date_as_nil
    xml = remove_element(Zugpferd::CII::Writer.new.write(invoice_with_every_date), DATE_PATHS.fetch("BT-2"), CII_NS)

    assert_nil Zugpferd::CII::Reader.new.read(xml).issue_date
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
    invoice.tax_breakdown = TaxBreakdown.new(tax_amount: subtotals.sum(BigDecimal(0), &:tax_amount), currency_code: "SEK")
    invoice.tax_breakdown.subtotals = subtotals
    invoice.monetary_totals = MonetaryTotals.new(
      line_extension_amount: "100.00", tax_exclusive_amount: "100.00",
      tax_inclusive_amount: tax_inclusive_amount, payable_amount: tax_inclusive_amount
    )
    invoice
  end
end
