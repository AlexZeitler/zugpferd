require "test_helper"

class UBLReaderTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include DecimalReadingTests
  include DateReadingTests
  include ChargeIndicatorReadingTests
  include Base64ReadingTests
  include ModelComparison
  include DocumentReadingTests

  FIXTURES = %w[invoice.xml credit-note.xml].map { |f| File.expand_path("../../fixtures/ubl/#{f}", __dir__) }.freeze
  NAMESPACES = UBL_NS

  TOTALS = "/ubl:Invoice/cac:LegalMonetaryTotal"
  TAX_SUBTOTAL = "/ubl:Invoice/cac:TaxTotal/cac:TaxSubtotal"
  LINE = "/ubl:Invoice/cac:InvoiceLine"
  ALLOWANCE = "/ubl:Invoice/cac:AllowanceCharge[cbc:ChargeIndicator='false']"
  CHARGE = "/ubl:Invoice/cac:AllowanceCharge[cbc:ChargeIndicator='true']"
  LINE_ALLOWANCE = "#{LINE}/cac:AllowanceCharge[cbc:ChargeIndicator='false']"
  LINE_CHARGE = "#{LINE}/cac:AllowanceCharge[cbc:ChargeIndicator='true']"

  DECIMAL_PATHS = {
    "BT-106" => "#{TOTALS}/cbc:LineExtensionAmount",
    "BT-107" => "#{TOTALS}/cbc:AllowanceTotalAmount",
    "BT-108" => "#{TOTALS}/cbc:ChargeTotalAmount",
    "BT-109" => "#{TOTALS}/cbc:TaxExclusiveAmount",
    "BT-110" => "/ubl:Invoice/cac:TaxTotal/cbc:TaxAmount[@currencyID='EUR']",
    "BT-111" => "/ubl:Invoice/cac:TaxTotal/cbc:TaxAmount[@currencyID='GBP']",
    "BT-112" => "#{TOTALS}/cbc:TaxInclusiveAmount",
    "BT-113" => "#{TOTALS}/cbc:PrepaidAmount",
    "BT-114" => "#{TOTALS}/cbc:PayableRoundingAmount",
    "BT-115" => "#{TOTALS}/cbc:PayableAmount",
    "BT-116" => "#{TAX_SUBTOTAL}/cbc:TaxableAmount",
    "BT-117" => "#{TAX_SUBTOTAL}/cbc:TaxAmount",
    "BT-119" => "#{TAX_SUBTOTAL}/cac:TaxCategory/cbc:Percent",
    "BT-129" => "#{LINE}/cbc:InvoicedQuantity",
    "BT-131" => "#{LINE}/cbc:LineExtensionAmount",
    "BT-146" => "#{LINE}/cac:Price/cbc:PriceAmount",
    "BT-149" => "#{LINE}/cac:Price/cbc:BaseQuantity",
    "BT-152" => "#{LINE}/cac:Item/cac:ClassifiedTaxCategory/cbc:Percent",
    "BT-92" => "#{ALLOWANCE}/cbc:Amount",
    "BT-93" => "#{ALLOWANCE}/cbc:BaseAmount",
    "BT-94" => "#{ALLOWANCE}/cbc:MultiplierFactorNumeric",
    "BT-96" => "#{ALLOWANCE}/cac:TaxCategory/cbc:Percent",
    "BT-99" => "#{CHARGE}/cbc:Amount",
    "BT-100" => "#{CHARGE}/cbc:BaseAmount",
    "BT-101" => "#{CHARGE}/cbc:MultiplierFactorNumeric",
    "BT-103" => "#{CHARGE}/cac:TaxCategory/cbc:Percent",
    "BT-136" => "#{LINE_ALLOWANCE}/cbc:Amount",
    "BT-137" => "#{LINE_ALLOWANCE}/cbc:BaseAmount",
    "BT-138" => "#{LINE_ALLOWANCE}/cbc:MultiplierFactorNumeric",
    "BT-141" => "#{LINE_CHARGE}/cbc:Amount",
    "BT-142" => "#{LINE_CHARGE}/cbc:BaseAmount",
    "BT-143" => "#{LINE_CHARGE}/cbc:MultiplierFactorNumeric"
  }.freeze

  CHARGE_INDICATOR_PATH = "(/ubl:Invoice/cac:AllowanceCharge)[2]/cbc:ChargeIndicator"

  ATTACHMENT_PATH =
    "/ubl:Invoice/cac:AdditionalDocumentReference/cac:Attachment/cbc:EmbeddedDocumentBinaryObject"

  REQUIRED_AMOUNT_PATH = "#{TOTALS}/cbc:PayableAmount"

  REQUIRED_DECIMALS = %w[
    BT-106 BT-109 BT-110 BT-112 BT-115 BT-116 BT-117 BT-129 BT-131 BT-146 BT-92 BT-99
    BT-136 BT-141
  ].freeze

  DATE_PATHS = {
    "BT-2" => "/ubl:Invoice/cbc:IssueDate",
    "BT-9" => "/ubl:Invoice/cbc:DueDate",
    "BT-26" => "/ubl:Invoice/cac:BillingReference/cac:InvoiceDocumentReference/cbc:IssueDate",
    "BT-72" => "/ubl:Invoice/cac:Delivery/cbc:ActualDeliveryDate",
    "BT-73" => "/ubl:Invoice/cac:InvoicePeriod/cbc:StartDate",
    "BT-74" => "/ubl:Invoice/cac:InvoicePeriod/cbc:EndDate",
    "BT-134" => "#{LINE}/cac:InvoicePeriod/cbc:StartDate",
    "BT-135" => "#{LINE}/cac:InvoicePeriod/cbc:EndDate"
  }.freeze

  VALID_DATES = {
    "2016-04-04" => Date.new(2016, 4, 4),
    "2016-04-04Z" => Date.new(2016, 4, 4),
    "2016-04-04+01:00" => Date.new(2016, 4, 4),
    "2016-04-04-14:00" => Date.new(2016, 4, 4),
    " 2016-04-04\n" => Date.new(2016, 4, 4),
    "2016-02-29" => Date.new(2016, 2, 29),
    "1582-10-10" => Date.new(1582, 10, 10, Date::GREGORIAN),
    "0001-01-01" => Date.new(1, 1, 1, Date::GREGORIAN)
  }.freeze

  # Date.parse read most of these, some depending on the day of reading
  INVALID_DATES = [
    "10", "Monday", "04.04.2016", "4 April 2016", "20160404", "2016-02-30", "2015-02-29",
    "2016-13-01", "2016-4-4", "16-04-04", "2016-04-04T10:00:00", "2016-04-04+15:00",
    "2016-04-04+01", "2016-04-04 Z", "2016/04/04", "",
    "1500-02-29", "0000-01-01", "١٢٣٤-٠٤-٠٤"
  ].freeze

  CN_NS = {
    "cn" => "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
    "cac" => UBL_NS["cac"],
    "cbc" => UBL_NS["cbc"]
  }.freeze

  def test_checks_credited_quantity_of_a_credit_note
    xml = replace_text(Zugpferd::UBL::Writer.new.write(build_sample_credit_note),
      "/cn:CreditNote/cac:CreditNoteLine/cbc:CreditedQuantity", "1e3", CN_NS)
    error = assert_raises(Zugpferd::InvalidValueError) { Zugpferd::UBL::Reader.new.read(xml) }

    assert_equal "BT-129", error.business_term
  end

  # BT-20 has its own element beside the payment means (BG-16)
  def test_reads_payment_terms_without_payment_means
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_payment_terms)
    doc = Zugpferd::UBL::Reader.new.read(remove_element(xml, "/ubl:Invoice/cac:PaymentMeans", UBL_NS))

    assert_equal "Zahlbar in 14 Tagen", doc.payment_terms
    assert_nil doc.payment_instructions
  end

  def test_reads_payment_terms_beside_payment_means
    doc = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice_with_payment_terms))

    assert_equal "Zahlbar in 14 Tagen", doc.payment_terms
    assert_equal "58", doc.payment_instructions.payment_means_code
  end

  def test_reads_no_payment_terms_when_the_invoice_has_none
    assert_nil Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(build_sample_invoice)).payment_terms
  end

  # BT-9 has its own place in a credit note, which has no cbc:DueDate
  CREDIT_NOTE_DUE_DATE = "/cn:CreditNote/cac:PaymentMeans/cbc:PaymentDueDate"

  def test_reads_due_date_of_a_credit_note
    xml = Zugpferd::UBL::Writer.new.write(build_sample_credit_note)
    refute_nil parse_xml(xml).at_xpath(CREDIT_NOTE_DUE_DATE, CN_NS)

    assert_equal Date.new(2024, 1, 25), Zugpferd::UBL::Reader.new.read(xml).due_date
  end

  def test_checks_due_date_of_a_credit_note
    xml = replace_text(Zugpferd::UBL::Writer.new.write(build_sample_credit_note),
      CREDIT_NOTE_DUE_DATE, "10", CN_NS)
    error = assert_raises(Zugpferd::InvalidValueError) { Zugpferd::UBL::Reader.new.read(xml) }

    assert_equal "BT-9", error.business_term
    assert_equal "10", error.value
  end

  # The reader keeps the document kind per call; a credit note read first
  # must not turn the next invoice into one, and the other way round
  def test_one_reader_reads_documents_of_both_kinds_in_turn
    invoice_xml, credit_note_xml = FIXTURES.map { |path| File.read(path) }
    reader = new_reader

    [credit_note_xml, invoice_xml, credit_note_xml].each do |xml|
      assert_same_model new_reader.read(xml), reader.read(Nokogiri::XML(xml))
    end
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
      xml = remove_element(File.read(path), "//cac:FinancialInstitutionBranch", NAMESPACES)

      assert_nil new_reader.read(xml).payment_instructions.credit_transfers.first.payment_service_provider_id, File.basename(path)
    end
  end

  def test_missing_issue_date_raises_missing_value_error
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_date)
    err = assert_raises(Zugpferd::MissingValueError) do
      Zugpferd::UBL::Reader.new.read(remove_element(xml, DATE_PATHS.fetch("BT-2"), UBL_NS))
    end
    assert_equal "BT-2", err.business_term
  end

  private

  def new_reader
    Zugpferd::UBL::Reader.new
  end

  def new_writer
    Zugpferd::UBL::Writer.new
  end

  def invoice_with_payment_terms
    build_sample_invoice.tap { |invoice| invoice.payment_terms = "Zahlbar in 14 Tagen" }
  end

  def read_date_with(business_term, value)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_date)
    Zugpferd::UBL::Reader.new.read(replace_text(xml, DATE_PATHS.fetch(business_term), value, UBL_NS))
  end

  def read_charge_indicator_with(value)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_decimal)
    Zugpferd::UBL::Reader.new.read(replace_text(xml, CHARGE_INDICATOR_PATH, value, UBL_NS))
  end

  def read_without_charge_indicator
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_decimal)
    Zugpferd::UBL::Reader.new.read(remove_element(xml, CHARGE_INDICATOR_PATH, UBL_NS))
  end

  def read_attachment_with(value)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_attachment)
    Zugpferd::UBL::Reader.new.read(replace_text(xml, ATTACHMENT_PATH, value, UBL_NS))
  end

  def read_with_child_element(invoice, xpath)
    xml = Zugpferd::UBL::Writer.new.write(invoice)
    Zugpferd::UBL::Reader.new.read(append_child_element(xml, xpath, UBL_NS))
  end

  def read_without(business_term)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_decimal)
    Zugpferd::UBL::Reader.new.read(remove_element(xml, DECIMAL_PATHS.fetch(business_term), UBL_NS))
  end

  def read_with(business_term, value)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_decimal)
    Zugpferd::UBL::Reader.new.read(replace_text(xml, DECIMAL_PATHS.fetch(business_term), value, UBL_NS))
  end
end
