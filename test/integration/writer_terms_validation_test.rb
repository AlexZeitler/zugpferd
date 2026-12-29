require "test_helper"

# The sample invoice with every business term of #91, #92, #103 to #110, the
# schemes of the legal registration identifiers (BT-30-1, BT-47-1) and a
# second credit transfer (BG-17), written as UBL Invoice and CreditNote and
# as CII, is valid against the XSD and the Schematron of EN 16931 and
# XRechnung, and every value is read back.
class WriterTermsValidationTest < Minitest::Test
  include SampleInvoice
  include ValidatorHelper
  include Zugpferd::Model

  OUTPUTS = {
    ubl_invoice: [:build_sample_invoice, Zugpferd::UBL, :ubl_invoice, %i[cen_ubl xrechnung_ubl]],
    ubl_credit_note: [:build_sample_credit_note, Zugpferd::UBL, :ubl_credit_note, %i[cen_ubl xrechnung_ubl]],
    cii_invoice: [:build_sample_invoice, Zugpferd::CII, :cii, %i[cen_cii xrechnung_cii]],
    cii_credit_note: [:build_sample_credit_note, Zugpferd::CII, :cii, %i[cen_cii xrechnung_cii]]
  }.freeze

  OUTPUTS.each do |name, (builder, syntax, schema_key, rule_sets)|
    define_method("test_#{name}_with_every_term_is_valid_and_read_back") do
      document = with_every_term(send(builder))
      xml = syntax::Writer.new(strict: true).write(document)

      schema_errors = schema_validator.validate(xml, schema_key: schema_key)
      assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"
      fatals = schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |error| error.flag == "fatal" }
      assert_empty fatals, fatals.map { |error| "[#{error.id}] #{error.text}" }.join("\n")
      assert_equal document.to_h, syntax::Reader.new.read(xml).to_h
    end
  end

  private

  def with_every_term(document)
    # The readers give the VAT breakdown the currency they find; the sample has none
    document.tax_breakdown.currency_code = "EUR"
    document.tax_breakdown.subtotals.each { |subtotal| subtotal.currency_code = "EUR" }
    document.notes = [InvoiceNote.new(content: "Thank you for your order", subject_code: "AAI")]
    document.tax_point_date = Date.new(2024, 1, 10)
    document.receiving_advice_reference = "RAR-1"
    document.despatch_advice_reference = "DAR-1"
    document.tender_or_lot_reference = "LOT-1"
    document.invoiced_object_identifier = Identifier.new(value: "OBJ-1", scheme: "AAA")
    document.seller.legal_registration_id = Identifier.new(value: "5923183878011", scheme: "0088")
    document.buyer.legal_registration_id = Identifier.new(value: "90000000-03083-72", scheme: "0204")
    document.payee = Payee.new(name: "Factoring AG", identifier: Identifier.new(value: "4000001987658", scheme: "0088"),
      legal_registration_id: Identifier.new(value: "HRB 1", scheme: "0204"))
    document.seller_tax_representative = SellerTaxRepresentative.new(name: "Tax Rep GmbH", vat_identifier: "DE987654321",
      postal_address: SellerTaxRepresentativeAddress.new(street_name: "Steuerweg 1", address_line_3: "Haus B",
        city_name: "Hamburg", postal_zone: "20095", country_subdivision: "Hamburg", country_code: "DE"))
    document.delivery = Delivery.new(
      party_name: "Lager Nord", location_identifier: Identifier.new(value: "4000001000005", scheme: "0088"),
      actual_delivery_date: Date.new(2024, 1, 10),
      invoicing_period: InvoicingPeriod.new(start_date: Date.new(2024, 1, 1), end_date: Date.new(2024, 1, 31)),
      deliver_to_address: DeliverToAddress.new(city_name: "Hamburg", postal_zone: "20095", country_code: "DE")
    )
    document.payment_instructions.payment_means_text = "Überweisung"
    document.payment_instructions.credit_transfers << CreditTransfer.new(account_id: "DE16000000002345678901")
    with_every_line_term(document.line_items.first)
    document
  end

  def with_every_line_term(line)
    line.purchase_order_line_reference = "PO-1.1"
    line.buyer_accounting_reference = "4217:65000"
    line.price.gross_amount = "110.00"
    line.price.discount_amount = "10.00"
    item = line.item
    item.buyers_identifier = "B-1034"
    item.standard_identifier = Identifier.new(value: "4012345000016", scheme: "0160")
    item.classifications = [Identifier.new(value: "31161500", scheme: "STI", scheme_version: "26")]
    item.origin_country_code = "DE"
    item.item_attributes = [ItemAttribute.new(name: "Material", value: "Steel")]
  end
end
