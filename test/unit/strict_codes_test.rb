require "test_helper"

# Writers raise for a code that is not in its code list of EN 16931
# (BR-CL-01 to BR-CL-26) instead of writing it: each is a finding of
# the StrictError, next to those of the amounts (see StrictAmountsTest).
# Unless the specification identifier (BT-24) lowers the rule or takes the
# code from a list of its own, as KoSIT validates an XRechnung; see
# Zugpferd::Specification. Most tests write an EN 16931 invoice, which CEN
# validates alone.
class StrictCodesTest < Minitest::Test
  include SampleInvoice
  include Zugpferd::Model

  WRITERS = [Zugpferd::UBL::Writer, Zugpferd::CII::Writer].freeze

  def test_generated_files_match_the_code_lists_of_the_schematron
    load File.expand_path("../../bin/generate-code-lists", __dir__)
    sources = CodeListGenerator::SYNTAXES.values.map { |config| File.join(SCHEMAS_PATH, config[:source]) }
    skip "the CEN Schematron is missing, run bin/setup-schemas" unless sources.all? { |source| File.exist?(source) }

    CodeListGenerator.files(SCHEMAS_PATH).each do |path, content|
      assert_equal content, File.read(File.expand_path("../../#{path}", __dir__)),
        "#{path} is out of date, run bin/generate-code-lists"
    end
  end

  def test_raises_for_a_unit_code_that_is_in_no_code_list
    invoice = build_en16931_invoice
    invoice.line_items.first.unit_code = "Stk"

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::StrictError) { writer.new.write(invoice) }

      assert_equal 1, error.findings.size
      assert_equal "BT-130", error.findings.first.business_term
      assert_equal "Stk", error.findings.first.value
      assert_equal 'BT-130 is not a valid code of BR-CL-23: "Stk"', error.message
    end
  end

  def test_raises_once_with_every_code_and_amount
    invoice = build_en16931_invoice
    invoice.line_items.first.unit_code = "Stk"
    invoice.seller.postal_address.country_code = "Germany"
    invoice.monetary_totals.payable_amount = BigDecimal("10.005")

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::StrictError) { writer.new.write(invoice) }

      assert_equal %w[BT-115 BT-130 BT-40], error.findings.map(&:business_term).sort
    end
  end

  def test_names_the_business_term_of_each_code
    {
      "BT-3" => ->(i) { i.type_code = "999" },
      "BT-5" => ->(i) { i.currency_code = "EURO" },
      "BT-6" => ->(i) { i.tax_currency_code = "EURO" },
      "BT-8" => ->(i) { i.tax_point_date_code = "XX" },
      "BT-18-1" => ->(i) { i.invoiced_object_identifier = Identifier.new(value: "OK-1", scheme: "XX") },
      "BT-21" => ->(i) { i.notes << InvoiceNote.new(content: "x", subject_code: "XYZ") },
      "BT-29-1" => ->(i) { i.seller.identifiers << Identifier.new(value: "4000001123452", scheme: "GLN") },
      "BT-30-1" => ->(i) { i.seller.legal_registration_id = Identifier.new(value: "HRB 1", scheme: "HRB") },
      "BT-34-1" => ->(i) { i.seller.electronic_address.scheme = "EMAIL" },
      "BT-40" => ->(i) { i.seller.postal_address.country_code = "Germany" },
      "BT-46-1" => ->(i) { i.buyer.identifier = Identifier.new(value: "4000001123452", scheme: "GLN") },
      "BT-47-1" => ->(i) { i.buyer.legal_registration_id = Identifier.new(value: "HRB 1", scheme: "HRB") },
      "BT-49-1" => ->(i) { i.buyer.electronic_address.scheme = "EMAIL" },
      "BT-55" => ->(i) { i.buyer.postal_address.country_code = "XX" },
      "BT-60-1" => ->(i) { i.payee = Payee.new(name: "x", identifier: Identifier.new(value: "1", scheme: "GLN")) },
      "BT-61-1" => ->(i) { i.payee = Payee.new(name: "x", legal_registration_id: Identifier.new(value: "1", scheme: "HRB")) },
      "BT-69" => ->(i) {
        i.seller_tax_representative = SellerTaxRepresentative.new(name: "x", vat_identifier: "DE1",
          postal_address: SellerTaxRepresentativeAddress.new(country_code: "Germany"))
      },
      "BT-71-1" => ->(i) { i.delivery = Delivery.new(location_identifier: Identifier.new(value: "68", scheme: "GLN")) },
      "BT-80" => ->(i) { i.delivery = Delivery.new(deliver_to_address: DeliverToAddress.new(country_code: "D")) },
      "BT-81" => ->(i) { i.payment_instructions.payment_means_code = "SEPA" },
      "BT-95" => ->(i) { i.allowance_charges << allowance_charge(false, tax_category_code: "X") },
      "BT-98" => ->(i) { i.allowance_charges << allowance_charge(false, reason_code: "FC") },
      "BT-102" => ->(i) { i.allowance_charges << allowance_charge(true, tax_category_code: "X") },
      "BT-105" => ->(i) { i.allowance_charges << allowance_charge(true, reason_code: "999") },
      "BT-118" => ->(i) { i.tax_breakdown.subtotals.first.category_code = "X" },
      "BT-110" => ->(i) { i.tax_breakdown.currency_code = "EURO" },
      "BT-121" => ->(i) { i.tax_breakdown.subtotals.first.exemption_reason_code = "VATEX-DE-1" },
      "BT-125-1" => ->(i) { i.additional_documents << attachment("application/zip") },
      "BT-128-1" => ->(i) { i.line_items.first.object_identifier_scheme = "XX" },
      "BT-140" => ->(i) { i.line_items.first.allowance_charges << line_allowance_charge(false, reason_code: "FC") },
      "BT-145" => ->(i) { i.line_items.first.allowance_charges << line_allowance_charge(true, reason_code: "95") },
      "BT-150" => ->(i) {
        i.line_items.first.price.base_quantity = 1
        i.line_items.first.price.base_quantity_unit_code = "Stk"
      },
      "BT-151" => ->(i) { i.line_items.first.item.tax_category = "X" },
      "BT-157-1" => ->(i) { i.line_items.first.item.standard_identifier = Identifier.new(value: "1", scheme: "GTIN") },
      "BT-158-1" => ->(i) { i.line_items.first.item.classifications << Identifier.new(value: "1", scheme: "CPV") },
      "BT-159" => ->(i) { i.line_items.first.item.origin_country_code = "Germany" }
    }.each do |business_term, change|
      WRITERS.each do |writer|
        invoice = build_en16931_invoice
        change.call(invoice)
        error = assert_raises(Zugpferd::StrictError, "#{business_term} #{writer}") do
          writer.new.write(invoice)
        end

        assert_equal [business_term], error.findings.map(&:business_term), "#{business_term} #{writer}"
      end
    end
  end

  # KoSIT validates the unit codes (BR-CL-23) and the item standard
  # identifier scheme (BR-CL-21) of an XRechnung as warnings
  def test_writes_an_xrechnung_with_codes_kosit_reports_as_warnings
    invoice = build_sample_invoice
    invoice.line_items.first.unit_code = "Stk"
    invoice.line_items.first.item.standard_identifier = Identifier.new(value: "1", scheme: "GTIN")

    WRITERS.each do |writer|
      assert_includes writer.new.write(invoice), "Stk"
    end
  end

  # The XRechnung extension takes XR01 to XR03 as schemes (BR-DEX-04), and
  # refuses what is in neither its list nor that of CEN under its own rule
  def test_writes_the_codes_of_the_xrechnung_extension
    extension = Zugpferd::Outgoing::BillingDocument::XRECHNUNG_3_0_EXTENSION
    invoice = build_sample_invoice
    invoice.customization_id = extension
    invoice.seller.identifiers << Identifier.new(value: "1", scheme: "XR01")

    WRITERS.each { |writer| assert_includes writer.new.write(invoice), "XR01" }

    invoice.seller.identifiers << Identifier.new(value: "2", scheme: "GLN")
    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::StrictError) { writer.new.write(invoice) }

      assert_equal 'BT-29-1 is not a valid code of BR-DEX-04: "GLN"', error.message
    end

    invoice = build_sample_invoice
    invoice.seller.identifiers << Identifier.new(value: "1", scheme: "XR01")
    WRITERS.each do |writer|
      assert_raises(Zugpferd::StrictError, "XR01 is for the extension only") { writer.new.write(invoice) }
    end
  end

  # CII writes no currency at the amounts of the VAT breakdown
  def test_ubl_checks_the_currency_of_a_vat_breakdown
    invoice = build_sample_invoice
    invoice.tax_breakdown.subtotals.first.currency_code = "EURO"

    error = assert_raises(Zugpferd::StrictError) { Zugpferd::UBL::Writer.new.write(invoice) }
    assert_equal ["BT-116"], error.findings.map(&:business_term)
  end

  # A currency a reader found on a document level allowance or charge is
  # checked as that of its amount (BT-92, BT-99); without one, the invoice
  # currency (BT-5) is written and checked once as BT-5
  def test_ubl_checks_the_currency_of_a_document_level_allowance_or_charge
    {false => "BT-92", true => "BT-99"}.each do |charge, business_term|
      invoice = build_sample_invoice
      invoice.allowance_charges << allowance_charge(charge, reason: "x", currency_code: "EURO")

      error = assert_raises(Zugpferd::StrictError) { Zugpferd::UBL::Writer.new.write(invoice) }
      assert_equal [business_term], error.findings.map(&:business_term)
    end

    invoice = build_sample_invoice
    invoice.allowance_charges << allowance_charge(false, reason: "x", currency_code: "EUR")
    invoice.allowance_charges << allowance_charge(true, reason: "y")
    assert Zugpferd::UBL::Writer.new.write(invoice)
  end

  # A VAT breakdown without a currency of its own is in the invoice currency
  # (BT-5): the writer checks that one, and writes no empty currencyID
  def test_writes_a_vat_breakdown_without_a_currency_in_the_invoice_currency
    invoice = build_sample_invoice
    invoice.currency_code = "USD"
    invoice.tax_breakdown.currency_code = nil
    invoice.tax_breakdown.subtotals.first.currency_code = nil

    WRITERS.each do |writer|
      doc = Nokogiri::XML(writer.new.write(invoice))
      currencies = doc.xpath("//@currencyID").map(&:value)

      assert_equal %w[USD], currencies.uniq, writer.name
    end
  end

  def test_writes_codes_of_the_code_lists
    invoice = build_sample_invoice
    invoice.tax_currency_code = "GBP"
    invoice.seller.identifiers << Identifier.new(value: "4000001123452", scheme: "0088")
    invoice.buyer.identifier = Identifier.new(value: "4000001987658", scheme: "0088")
    invoice.delivery = Delivery.new(deliver_to_address: DeliverToAddress.new(country_code: "AT"))
    invoice.allowance_charges << allowance_charge(false, reason_code: "95")
    invoice.allowance_charges << allowance_charge(true, reason_code: "FC")
    invoice.line_items.first.allowance_charges << line_allowance_charge(false, reason_code: "95")
    invoice.line_items.first.allowance_charges << line_allowance_charge(true, reason_code: "FC")
    invoice.additional_documents << attachment("application/pdf")
    invoice.line_items.first.price.base_quantity = 1
    invoice.line_items.first.price.base_quantity_unit_code = "HUR"

    WRITERS.each { |writer| writer.new.write(invoice) }
  end

  # The UBL Schematron allows SEPA as the scheme of an identifier of the
  # seller (BT-29-1), where the UBL writer refuses it, as it writes the
  # creditor identifier (BT-90) there; the CII Schematron not at all. So
  # the writers allow the ISO 6523 ICD list only
  def test_refuses_sepa_as_the_scheme_of_a_buyer_identifier
    invoice = build_sample_invoice
    invoice.buyer.identifier = Identifier.new(value: "DE98ZZZ09999999999", scheme: "SEPA")

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::StrictError) { writer.new.write(invoice) }
      assert_equal ["BT-46-1"], error.findings.map(&:business_term), writer.name
    end
  end

  # As the Schematron: whitespace around a code, and the case of a VAT
  # exemption reason, do not matter. The code is written as given
  def test_ignores_whitespace_and_the_case_of_exemption_reasons
    invoice = build_sample_invoice
    invoice.line_items.first.unit_code = " C62 "
    invoice.tax_breakdown.subtotals.first.exemption_reason_code = "vatex-eu-o"

    WRITERS.each do |writer|
      assert_includes writer.new.write(invoice), "vatex-eu-o"
    end
  end

  # BR-CL-24 compares the MIME code as it is, without normalize-space
  def test_refuses_whitespace_around_a_mime_code
    invoice = build_sample_invoice
    invoice.additional_documents << attachment(" application/pdf")

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::StrictError) { writer.new.write(invoice) }
      assert_equal ["BT-125-1"], error.findings.map(&:business_term)
    end
  end

  # The CEN Schematrons of UBL and CII differ in the country list of 1.3.15
  def test_checks_with_the_code_lists_of_its_syntax
    ubl = Zugpferd::UBL::CodeLists::CODES.fetch("BR-CL-14")
    cii = Zugpferd::CII::CodeLists::CODES.fetch("BR-CL-14")
    skip "the country lists of UBL and CII are the same" if ubl == cii

    code = (ubl - cii).first
    invoice = build_sample_invoice
    invoice.seller.postal_address.country_code = code

    Zugpferd::UBL::Writer.new.write(invoice)
    assert_raises(Zugpferd::StrictError) { Zugpferd::CII::Writer.new.write(invoice) }
  end

  private

  # The sample as an EN 16931 invoice, which CEN validates alone
  def build_en16931_invoice
    invoice = build_sample_invoice
    invoice.customization_id = Zugpferd::Outgoing::BillingDocument::EN16931
    invoice
  end

  def allowance_charge(charge, **attributes)
    AllowanceCharge.new(charge_indicator: charge, amount: 1, tax_category_code: "S", tax_percent: 19, **attributes)
  end

  def line_allowance_charge(charge, **attributes)
    LineAllowanceCharge.new(charge_indicator: charge, amount: 1, **attributes)
  end

  def attachment(mime_code)
    AdditionalDocument.new(id: "A-1", content: "data", mime_code: mime_code, filename: "a.bin")
  end
end
