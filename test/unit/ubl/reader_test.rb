require "test_helper"

class UBLReaderTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include DecimalReadingTests

  TOTALS = "/ubl:Invoice/cac:LegalMonetaryTotal"
  TAX_SUBTOTAL = "/ubl:Invoice/cac:TaxTotal/cac:TaxSubtotal"
  LINE = "/ubl:Invoice/cac:InvoiceLine"
  ALLOWANCE = "/ubl:Invoice/cac:AllowanceCharge[cbc:ChargeIndicator='false']"
  CHARGE = "/ubl:Invoice/cac:AllowanceCharge[cbc:ChargeIndicator='true']"

  DECIMAL_PATHS = {
    "BT-106" => "#{TOTALS}/cbc:LineExtensionAmount",
    "BT-107" => "#{TOTALS}/cbc:AllowanceTotalAmount",
    "BT-108" => "#{TOTALS}/cbc:ChargeTotalAmount",
    "BT-109" => "#{TOTALS}/cbc:TaxExclusiveAmount",
    "BT-110" => "/ubl:Invoice/cac:TaxTotal/cbc:TaxAmount",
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
  }.freeze

  CN_NS = {
    "cn" => "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
    "cac" => UBL_NS["cac"],
    "cbc" => UBL_NS["cbc"],
  }.freeze

  def test_checks_credited_quantity_of_a_credit_note
    xml = replace_text(Zugpferd::UBL::Writer.new.write(build_sample_credit_note),
                       "/cn:CreditNote/cac:CreditNoteLine/cbc:CreditedQuantity", "1e3", CN_NS)
    error = assert_raises(Zugpferd::InvalidValueError) { Zugpferd::UBL::Reader.new.read(xml) }

    assert_equal "BT-129", error.business_term
  end

  private

  def read_with(business_term, value)
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_every_decimal)
    Zugpferd::UBL::Reader.new.read(replace_text(xml, DECIMAL_PATHS.fetch(business_term), value, UBL_NS))
  end
end
