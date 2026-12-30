require "test_helper"

# Outgoing documents that keep the rules of Outgoing::DocumentRules, one per
# VAT category with the identifiers it requires, and one with payee, seller
# tax representative, notes and allowances with a percentage, are valid
# against the XSD and the Schematron of EN 16931 and XRechnung, as UBL
# Invoice, UBL CreditNote and CII.
class OutgoingRulesValidationTest < Minitest::Test
  include OutgoingSample
  include ValidatorHelper

  Outgoing = Zugpferd::Outgoing

  CATEGORIES = {
    "S" => [VatCategory.standard(19), {}],
    "Z" => [VatCategory.zero_rated, {}],
    "E" => [VatCategory.exempt(reason_code: "VATEX-EU-132"), {}],
    "AE" => [VatCategory.reverse_charge(reason_code: "VATEX-EU-AE"), {buyer_vat_identifier: "ATU12345678"}],
    "K" => [VatCategory.intra_community(reason_code: "VATEX-EU-IC"), {buyer_vat_identifier: "ATU12345678", delivery: true}],
    "G" => [VatCategory.export(reason_code: "VATEX-EU-G"), {}],
    "O" => [VatCategory.not_subject(reason_code: "VATEX-EU-O"), {seller_vat_identifier: nil}],
    "L" => [VatCategory.canary_islands(7), {}],
    "M" => [VatCategory.ceuta_and_melilla(4), {}]
  }.freeze

  OUTPUTS = {
    "ubl_invoice" => ["380", Zugpferd::UBL::Writer, :ubl_invoice, %i[cen_ubl xrechnung_ubl]],
    "ubl_credit_note" => ["381", Zugpferd::UBL::Writer, :ubl_credit_note, %i[cen_ubl xrechnung_ubl]],
    "cii" => ["380", Zugpferd::CII::Writer, :cii, %i[cen_cii xrechnung_cii]]
  }.freeze

  CATEGORIES.each do |code, (vat_category, options)|
    OUTPUTS.each do |output, (type_code, writer, schema_key, rule_sets)|
      define_method("test_#{code.downcase}_as_#{output}_is_valid") do
        assert_valid writer.new.write(document_with(vat_category, type_code: type_code, **options)),
          schema_key, rule_sets
      end
    end
  end

  OUTPUTS.each do |output, (type_code, writer, schema_key, rule_sets)|
    define_method("test_payee_tax_representative_notes_and_percentages_as_#{output}_are_valid") do
      document = document_with(VatCategory.standard(19), type_code: type_code, seller_vat_identifier: nil) do |invoice|
        invoice.seller_tax_representative(name: "Tax Rep GmbH", vat_identifier: "DE987654321",
          postal_address: {country_code: "DE", city_name: "Hamburg", postal_zone: "20095"})
        invoice.payee(name: "Factoring AG", identifier: Outgoing::Identifier.new(value: "4000001987658", scheme: "0088"))
        invoice.note(content: "Thank you for your order", subject_code: "AAI")
        invoice.note(content: "Delivered in two parts")
        invoice.allowance(amount: "1.00", base_amount: "10.00", percentage: 10, reason: "Discount",
          vat_category: VatCategory.standard(19))
      end

      assert_valid writer.new.write(document), schema_key, rule_sets
    end
  end

  private

  def document_with(vat_category, type_code:, seller_vat_identifier: "DE123456789", buyer_vat_identifier: nil,
    delivery: false)
    outgoing_document(seller_vat_identifier: seller_vat_identifier, type_code: type_code) do |invoice|
      invoice.buyer(name: "Buyer AG", vat_identifier: buyer_vat_identifier) do |buyer|
        buyer.electronic_address(value: "buyer@example.com", scheme: "EM")
        buyer.postal_address(country_code: "AT", city_name: "Wien", postal_zone: "1010")
      end
      if delivery
        invoice.delivery_date = Date.new(2024, 6, 10)
        invoice.deliver_to_address(country_code: "AT", city_name: "Wien", postal_zone: "1100")
      end
      invoice.line(**sample_line("1", "10.00"), vat_category: vat_category) do |line|
        line.allowance(amount: "1.00", base_amount: "10.00", percentage: 10, reason: "Discount")
        line.net_amount = "9.00"
      end
      yield invoice if block_given?
    end
  end

  def assert_valid(xml, schema_key, rule_sets)
    schema_errors = schema_validator.validate(xml, schema_key: schema_key)
    assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"
    fatals = schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |error| error.flag == "fatal" }
    assert_empty fatals, fatals.map { |error| "[#{error.id}] #{error.text}" }.join("\n")
  end
end
