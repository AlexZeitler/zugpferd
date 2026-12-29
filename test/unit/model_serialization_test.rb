require "test_helper"
require "minitest/mock"

# Model#to_h, #as_json and #to_json (Model::Serializable).
class ModelSerializationTest < Minitest::Test
  include Zugpferd::Model
  include SampleInvoice

  # Every attribute of a document, sorted
  BILLING_DOCUMENT_ATTRIBUTES = %i[
    additional_documents allowance_charges buyer buyer_accounting_reference buyer_reference
    contract_reference currency_code customization_id delivery despatch_advice_reference due_date
    invoiced_object_identifier issue_date line_items monetary_totals notes number payee
    payment_instructions payment_terms preceding_invoices profile_id project_reference purchase_order_reference
    receiving_advice_reference seller seller_order_reference seller_tax_representative tax_breakdown
    tax_currency_code tax_point_date tax_point_date_code tender_or_lot_reference type_code
  ].freeze

  def test_to_h_keeps_the_values_of_the_model
    hash = build_sample_invoice.to_h

    assert_equal "TEST-001", hash[:number]
    assert_equal Date.new(2024, 1, 15), hash[:issue_date]
    assert_equal BigDecimal(119), hash[:monetary_totals][:payable_amount]
    assert_instance_of BigDecimal, hash[:monetary_totals][:payable_amount]
    assert_equal "Berlin", hash[:seller][:postal_address][:city_name]
    assert_equal "Test Item", hash[:line_items].first[:item][:name]
    assert_equal BigDecimal(19), hash[:tax_breakdown][:subtotals].first[:percent]
  end

  def test_to_h_has_every_attribute_also_the_unset_ones
    hash = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15)).to_h

    assert_equal BILLING_DOCUMENT_ATTRIBUTES, hash.keys
    assert_nil hash[:seller]
    assert_nil hash[:due_date]
    assert_equal [], hash[:line_items]
  end

  def test_keys_are_sorted
    [build_sample_invoice, *one_of_each_model].each do |model|
      assert_equal model.to_h.keys.sort, model.to_h.keys, model.class.name
      assert_equal model.as_json.keys.sort, model.as_json.keys, model.class.name
    end
  end

  def test_as_json_has_the_keys_of_to_h_as_strings
    invoice = build_sample_invoice

    assert_equal invoice.to_h.keys.map(&:to_s), invoice.as_json.keys
    assert_equal invoice.to_h[:seller].keys.map(&:to_s), invoice.as_json["seller"].keys
  end

  # As the UBL and CII writers write them: no exponent, no trailing zeros
  def test_as_json_writes_a_decimal_as_a_string_of_its_digits
    {"119.00" => "119", "100.50" => "100.5", "-5.10" => "-5.1", "0" => "0", "0.00001" => "0.00001",
     "0.000123456789012345678" => "0.000123456789012345678",
     "12345678901234567.89" => "12345678901234567.89"}.each do |amount, json|
      assert_equal json, Price.new(amount: amount).as_json["amount"], amount
    end
  end

  # One place for the format of a decimal: if the writers write it
  # differently one day, the JSON follows
  def test_as_json_writes_a_decimal_with_the_format_of_the_writers
    Zugpferd::ValueFormatter.stub(:format_decimal, ->(value) { "formatted #{value.to_s("F")}" }) do
      assert_equal "formatted 119.0", Price.new(amount: "119.00").as_json["amount"]
    end
  end

  # A JSON number would come back as 1.2345678901234568e+16 from most parsers
  def test_a_decimal_keeps_every_digit_through_json
    price = Price.new(amount: "12345678901234567.89", base_quantity: "0.000123456789012345678")
    parsed = JSON.parse(price.to_json)

    assert_equal price.amount, BigDecimal(parsed["amount"])
    assert_equal price.base_quantity, BigDecimal(parsed["base_quantity"])
  end

  def test_as_json_writes_a_date_in_iso_8601
    json = build_sample_invoice.as_json

    assert_equal "2024-01-15", json["issue_date"]
    assert_equal "2024-01-25", json["due_date"]
  end

  def test_as_json_keeps_strings_booleans_and_nil_as_they_are
    address = SellerAddress.new(country_code: "DE", postal_zone: "01067")

    assert_equal "01067", address.as_json["postal_zone"]
    assert_nil address.as_json["street_name"]
    assert_equal false, AllowanceCharge.new(charge_indicator: false, amount: "10").as_json["charge_indicator"]
    assert_equal true, LineAllowanceCharge.new(charge_indicator: true, amount: "10").as_json["charge_indicator"]
  end

  def test_as_json_writes_an_attached_document_in_base64
    pdf = "%PDF-1.7\n\xE2\xE3\xCF\xD3".b
    document = AdditionalDocument.new(id: "A-1", content: pdf, mime_code: "application/pdf")

    assert_equal [pdf].pack("m0"), document.as_json["content"]
    assert_equal pdf, JSON.parse(document.to_json)["content"].unpack1("m0")
    assert_equal "A-1", document.as_json["id"]
  end

  # Bytes are bytes, whatever the encoding of the String says
  def test_as_json_writes_an_attached_text_file_in_base64_as_well
    document = AdditionalDocument.new(id: "A-1", content: "Stundenzettel Köln", mime_code: "text/plain")

    assert_equal "Stundenzettel Köln", document.as_json["content"].unpack1("m0").force_encoding(Encoding::UTF_8)
  end

  def test_as_json_writes_a_missing_attached_document_as_nil
    assert_nil AdditionalDocument.new(id: "A-1", external_uri: "https://example.com/a.pdf").as_json["content"]
  end

  def test_to_h_keeps_the_bytes_of_an_attached_document
    pdf = "%PDF-1.7\n\xE2\xE3".b

    assert_equal pdf, AdditionalDocument.new(id: "A-1", content: pdf).to_h[:content]
  end

  def test_to_json_is_as_json_in_json
    invoice = build_sample_invoice

    assert_equal invoice.as_json, JSON.parse(invoice.to_json)
  end

  def test_json_generate_and_pretty_generate_take_a_model
    invoice = build_sample_invoice

    assert_equal invoice.to_json, JSON.generate(invoice)
    assert_equal invoice.as_json, JSON.parse(JSON.pretty_generate(invoice))
    assert_includes JSON.pretty_generate(invoice), %(\n  "buyer": {\n    "contact": null,)
  end

  def test_every_document_class
    [Invoice, CreditNote, CorrectedInvoice, SelfBilledInvoice, PartialInvoice, PrepaymentInvoice].each do |document_class|
      document = document_class.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))

      assert_equal BILLING_DOCUMENT_ATTRIBUTES, document.to_h.keys, document_class.name
      assert_equal document_class::TYPE_CODE, JSON.parse(document.to_json)["type_code"]
    end
  end

  def test_a_model_of_a_document_on_its_own
    seller = Seller.new(name: "Seller GmbH", postal_address: SellerAddress.new(country_code: "DE"))

    assert_equal({"country_code" => "DE"}, JSON.parse(seller.to_json)["postal_address"].compact)
    assert_equal "Seller GmbH", seller.to_h[:name]
  end

  def test_identifiers_are_hashes_with_value_and_scheme
    seller = Seller.new(name: "Seller GmbH", identifiers: [Identifier.new(value: "4000001123452", scheme: "0088")],
      electronic_address: Identifier.new(value: "seller@example.com", scheme: "EM"))

    assert_equal [{scheme: "0088", scheme_version: nil, value: "4000001123452"}], seller.to_h[:identifiers]
    assert_equal({"scheme" => "EM", "scheme_version" => nil, "value" => "seller@example.com"},
      seller.as_json["electronic_address"])
  end

  # The attributes are taken from the writers of a model. An attribute
  # without a writer would be missing, a writer of no attribute would add
  # one; both show here
  def test_every_reader_of_every_model_is_serialized
    [Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15)), *one_of_each_model].each do |model|
      readers = model.class.public_instance_methods - Object.public_instance_methods -
        Serializable.public_instance_methods
      readers = readers.reject { |name| name.end_with?("=", "?") }

      assert_equal readers.sort, model.to_h.keys, model.class.name
    end
  end

  def test_every_model_includes_serializable
    models = Zugpferd::Model.constants.map { |name| Zugpferd::Model.const_get(name) }.grep(Class)

    models.each { |model| assert_includes model.ancestors, Serializable, model.name }
    assert_equal models.reject { |model| model < BillingDocument }.sort_by(&:name),
      one_of_each_model.map(&:class).sort_by(&:name)
  end

  private

  # One of each model that is part of a document
  def one_of_each_model
    [
      Seller.new(name: "x"), Buyer.new(name: "x"), Identifier.new(value: "x"),
      SellerAddress.new(country_code: "DE"), BuyerAddress.new(country_code: "DE"),
      DeliverToAddress.new(country_code: "DE"), SellerContact.new, BuyerContact.new,
      LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 1),
      LineAllowanceCharge.new(charge_indicator: true, amount: 1),
      Item.new(name: "x"), Price.new(amount: 1),
      MonetaryTotals.new(line_extension_amount: 1, tax_exclusive_amount: 1, tax_inclusive_amount: 1, payable_amount: 1),
      TaxBreakdown.new(tax_amount: 1, currency_code: "EUR"),
      TaxSubtotal.new(taxable_amount: 1, tax_amount: 1, category_code: "S", currency_code: "EUR"),
      PaymentInstructions.new(payment_means_code: "58"),
      AllowanceCharge.new(charge_indicator: true, amount: 1),
      PrecedingInvoice.new(number: "RE-0"),
      AdditionalDocument.new(id: "A-1"),
      CreditTransfer.new, PaymentCard.new, DirectDebit.new, Delivery.new, InvoicingPeriod.new,
      InvoiceNote.new(content: "x"),
      ItemAttribute.new(name: "x", value: "y"), Payee.new(name: "x"),
      SellerTaxRepresentative.new(name: "x"), SellerTaxRepresentativeAddress.new(country_code: "DE")
    ]
  end
end
