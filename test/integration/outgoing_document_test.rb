require "test_helper"

# Outgoing documents with derived totals and VAT breakdown, written to UBL
# and CII, against the XSD, the CEN EN 16931 and the XRechnung Schematron.
class OutgoingDocumentIntegrationTest < Minitest::Test
  include OutgoingSample
  include ValidatorHelper

  SYNTAXES = {
    ubl_invoice: [Zugpferd::UBL::Writer, "380", %i[cen_ubl xrechnung_ubl]],
    ubl_credit_note: [Zugpferd::UBL::Writer, "381", %i[cen_ubl xrechnung_ubl]],
    cii: [Zugpferd::CII::Writer, "380", %i[cen_cii xrechnung_cii]]
  }.freeze

  DOCUMENTS = %i[two_rates_with_allowance_and_charge exempt_and_zero_rated not_subject_to_vat
    vat_rounded_per_line].freeze

  SYNTAXES.each do |schema_key, (writer, type_code, rule_sets)|
    DOCUMENTS.each do |document|
      define_method("test_#{schema_key}_#{document}_is_valid") do
        assert_valid writer.new.write(send(document, type_code)), schema_key: schema_key, rule_sets: rule_sets
      end
    end
  end

  private

  # Two rates of S, an allowance and a charge on document level, a paid
  # amount, periods, and a price per 10 pieces
  def two_rates_with_allowance_and_charge(type_code)
    standard = VatCategory.standard(19)
    reduced = VatCategory.standard(7)
    outgoing_document(type_code: type_code, prepaid_amount: "50.00") do |invoice|
      invoice.invoicing_period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      invoice.line(id: "1", quantity: 30, unit_code: "C62", net_amount: "90.04", net_price: "33.348",
        price_base_quantity: 10, item_name: "Screws", vat_category: standard) do |line|
        line.allowance(amount: "10.00", reason: "Discount")
        line.period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      end
      invoice.line(**sample_line("2", "33.35"), vat_category: reduced)
      invoice.allowance(amount: "5.00", vat_category: standard, reason: "Discount")
      invoice.charge(amount: "4.99", vat_category: reduced, reason: "Freight")
    end
  end

  def exempt_and_zero_rated(type_code)
    outgoing_document(type_code: type_code) do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.exempt(reason: "Exempt", reason_code: "VATEX-EU-132"))
      invoice.line(**sample_line("2", "25.50"), vat_category: VatCategory.zero_rated)
      invoice.line(**sample_line("3", "10.00"), vat_category: VatCategory.standard(19))
    end
  end

  # O allows no VAT identifier of the seller (BR-O-02)
  def not_subject_to_vat(type_code)
    outgoing_document(type_code: type_code, seller_vat_identifier: nil) do |invoice|
      invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.not_subject(reason: "Not subject to VAT"))
    end
  end

  # BT-117 as an ERP rounds it per line: 3 x 0.01 instead of 0.02 for 0.15
  # at 10 % (BR-CO-17), with the parties given in full
  def vat_rounded_per_line(type_code)
    ten_percent = VatCategory.standard(10)
    outgoing_document(type_code: type_code) do |invoice|
      invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
        seller.identifier(value: "4000001123452", scheme: "0088")
        seller.electronic_address(value: "seller@example.com", scheme: "EM")
        seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115", street_name: "Teststr. 1")
        seller.contact(name: "Contact", telephone: "+49 123456", email: "seller@example.com")
      end
      invoice.buyer(name: "Buyer AG", vat_identifier: "DE987654321") do |buyer|
        buyer.identifier(value: "4000001987658", scheme: "0088")
        buyer.electronic_address(value: "buyer@example.com", scheme: "EM")
        buyer.postal_address(country_code: "DE", city_name: "Munich", postal_zone: "80331")
      end
      invoice.deliver_to_address(country_code: "DE", city_name: "Hamburg", postal_zone: "20095")
      3.times { |index| invoice.line(**sample_line((index + 1).to_s, "0.05"), vat_category: ten_percent) }
      invoice.vat_amount(ten_percent, "0.03")
    end
  end

  def assert_valid(xml, schema_key:, rule_sets:)
    schema_errors = schema_validator.validate(xml, schema_key: schema_key)
    assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"

    errors = schematron_validator.validate_all(xml, rule_sets: rule_sets)
    fatal = errors.select { |error| error.flag == "fatal" }
    assert_empty fatal, "Fatal Schematron errors:\n#{fatal.map { |error| "[#{error.id}] #{error.text}" }.join("\n")}"
  end
end
