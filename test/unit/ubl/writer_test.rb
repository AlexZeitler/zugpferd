require "test_helper"

class UBLWriterTest < Minitest::Test
  include XmlHelper
  include Zugpferd::Model

  # XML 1.0 allows no control characters but tab, line feed and carriage
  # return. A vertical tab and a form feed are line breaks of Word
  def test_cleans_the_characters_that_xml_does_not_allow
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15),
      notes: [InvoiceNote.new(content: "Zeile 1\vZeile 2\fZeile 3\u0000\u0002 \tä€\u{1F600}\uFFFE")])
    invoice.line_items << LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C\u000262", line_extension_amount: 10)
    xml = Zugpferd::UBL::Writer.new.write(invoice)
    doc = Nokogiri::XML(xml) { |config| config.strict }

    assert_equal "Zeile 1\nZeile 2\nZeile 3 \tä€\u{1F600}", doc.at_xpath("/ubl:Invoice/cbc:Note", UBL_NS).text
    assert_equal "C62", doc.at_xpath("//cbc:InvoicedQuantity/@unitCode", UBL_NS).text
  end

  def test_raises_for_a_text_that_is_no_valid_utf8
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15), notes: [InvoiceNote.new(content: "M\xFCller")])

    error = assert_raises(ArgumentError) { Zugpferd::UBL::Writer.new.write(invoice) }
    assert_equal "Cannot write Note: its text is no valid UTF-8", error.message
  end

  def test_writes_a_time_as_its_day
    time = Time.new(2024, 6, 15, 23, 30, 0, "+02:00")
    invoice = Invoice.new(number: "RE-1", issue_date: time, due_date: time, tax_point_date: time,
      delivery: Delivery.new(actual_delivery_date: time.to_datetime,
        invoicing_period: InvoicingPeriod.new(start_date: time, end_date: time)))
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: time)
    invoice.line_items << LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 10,
      period_start_date: time, period_end_date: time)
    dates = write(invoice).xpath("//*[contains(local-name(), 'Date')][not(*)]").map(&:text)

    assert_equal 9, dates.size
    assert_equal ["2024-06-15"], dates.uniq
  end

  def test_writes_a_time_as_payment_due_date_of_a_credit_note
    credit_note = CreditNote.new(number: "GS-1", issue_date: Date.new(2024, 6, 15), due_date: Time.new(2024, 7, 1, 8, 0, 0, "+02:00"))
    credit_note.payment_instructions = PaymentInstructions.new(payment_means_code: "58")
    doc = parse_xml(Zugpferd::UBL::Writer.new.write(credit_note))

    assert_equal "2024-07-01", doc.at_xpath("//cbc:PaymentDueDate", "cbc" => UBL_NS["cbc"]).text
  end

  def test_writes_a_date_given_as_string_as_it_is
    invoice = Invoice.new(number: "RE-1", issue_date: "2024-06-15")

    assert_equal "2024-06-15", xpath_text(write(invoice), "/ubl:Invoice/cbc:IssueDate")
  end

  def test_writes_seller_tax_registration_identifier
    doc = write(invoice_with_seller_tax_ids)
    schemes = doc.xpath("/ubl:Invoice/cac:AccountingSupplierParty/cac:Party/cac:PartyTaxScheme", UBL_NS)

    assert_equal %w[DE123456789 201/113/40209], schemes.map { |s| xpath_text(s, "cbc:CompanyID") }
    assert_equal %w[VAT FC], schemes.map { |s| xpath_text(s, "cac:TaxScheme/cbc:ID") }
  end

  def test_omits_tax_registration_identifier_by_default
    invoice = invoice_with_seller_tax_ids
    invoice.seller.tax_registration_identifier = nil
    schemes = write(invoice).xpath("//cac:AccountingSupplierParty//cac:PartyTaxScheme/cac:TaxScheme/cbc:ID", UBL_NS)

    assert_equal %w[VAT], schemes.map(&:text)
  end

  def test_seller_tax_registration_identifier_survives_roundtrip
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_seller_tax_ids)
    seller = Zugpferd::UBL::Reader.new.read(xml).seller

    assert_equal "201/113/40209", seller.tax_registration_identifier
    assert_equal "DE123456789", seller.vat_identifier
  end

  def test_ignores_tax_registration_identifier_of_buyer_when_reading
    invoice = invoice_with_seller_tax_ids
    invoice.buyer = Buyer.new(name: "Buyer AG", vat_identifier: "DE987654321")
    doc = write(invoice)
    vat = doc.at_xpath("//cac:AccountingCustomerParty//cac:PartyTaxScheme", UBL_NS)
    fc = vat.dup
    fc.at_xpath("cbc:CompanyID", UBL_NS).content = "99/999/99999"
    fc.at_xpath("cac:TaxScheme/cbc:ID", UBL_NS).content = "FC"
    vat.add_next_sibling(fc)
    read = Zugpferd::UBL::Reader.new.read(doc.to_xml)

    refute_includes read.buyer.to_h.values, "99/999/99999"
    assert_equal "201/113/40209", read.seller.tax_registration_identifier
  end

  def test_writes_each_seller_identifier_as_party_identification
    invoice = invoice_with_seller_tax_ids
    invoice.seller.identifiers = [Identifier.new(value: "S-1"), Identifier.new(value: "4000001123452", scheme: "0088")]
    ids = write(invoice).xpath("//cac:AccountingSupplierParty/cac:Party/cac:PartyIdentification/cbc:ID", UBL_NS)

    assert_equal %w[S-1 4000001123452], ids.map(&:text)
    assert_equal [nil, "0088"], ids.map { |id| id["schemeID"] }
  end

  def test_seller_identifiers_and_creditor_identifier_survive_roundtrip
    invoice = invoice_with_due_date
    invoice.seller = Seller.new(name: "Seller GmbH", identifiers: [
      Identifier.new(value: "S-1"), Identifier.new(value: "4000001123452", scheme: "0088")
    ])
    invoice.payment_instructions.direct_debit = DirectDebit.new(creditor_reference_id: "DE98ZZZ09999999999")
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal [["S-1", nil], ["4000001123452", "0088"]], read.seller.identifiers.map { |id| [id.value, id.scheme] }
    assert_equal "DE98ZZZ09999999999", read.payment_instructions.direct_debit.creditor_reference_id
  end

  def test_reads_no_seller_identifier_with_the_scheme_sepa_of_the_creditor_identifier
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_seller_tax_ids).sub(
      "<cac:PartyLegalEntity>",
      '<cac:PartyIdentification><cbc:ID schemeID="SEPA">DE98ZZZ09999999999</cbc:ID></cac:PartyIdentification>' \
      "<cac:PartyLegalEntity>"
    )

    assert_empty Zugpferd::UBL::Reader.new.read(xml).seller.identifiers
  end

  def test_raises_for_a_seller_identifier_with_the_scheme_sepa
    invoice = invoice_with_seller_tax_ids
    invoice.seller.identifiers << Identifier.new(value: "DE98ZZZ09999999999", scheme: "SEPA")

    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::UBL::Writer.new.write(invoice) }
    assert_equal "BT-29", error.business_term
    assert_includes error.ways_out.first, "direct debit (BG-19)"
  end

  def test_writes_buyer_identifier_and_electronic_address_with_scheme
    invoice = invoice_with_seller_tax_ids
    invoice.buyer = Buyer.new(name: "Buyer AG",
      identifier: Identifier.new(value: "4000001987658", scheme: "0088"),
      electronic_address: Identifier.new(value: "04011000-1234512345-06", scheme: "0204"))
    party = write(invoice).at_xpath("//cac:AccountingCustomerParty/cac:Party", UBL_NS)

    assert_equal %w[EndpointID PartyIdentification PartyLegalEntity], party.element_children.map(&:name)
    assert_equal "0204", party.at_xpath("cbc:EndpointID", UBL_NS)["schemeID"]
    assert_equal "0088", party.at_xpath("cac:PartyIdentification/cbc:ID", UBL_NS)["schemeID"]
  end

  def test_buyer_identifier_and_electronic_address_survive_roundtrip
    invoice = invoice_with_seller_tax_ids
    invoice.buyer = Buyer.new(name: "Buyer AG",
      identifier: Identifier.new(value: "B-1"),
      electronic_address: Identifier.new(value: "04011000-1234512345-06", scheme: "0204"))
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).buyer

    assert_equal ["B-1", nil], [read.identifier.value, read.identifier.scheme]
    assert_equal %w[04011000-1234512345-06 0204], [read.electronic_address.value, read.electronic_address.scheme]
  end

  def test_reads_the_first_of_several_buyer_identifiers_that_the_schema_allows
    invoice = invoice_with_seller_tax_ids
    invoice.buyer = Buyer.new(name: "Buyer AG", identifier: Identifier.new(value: "B-1"))
    xml = Zugpferd::UBL::Writer.new.write(invoice).sub(
      %r{(<cac:AccountingCustomerParty>.*?</cac:PartyIdentification>)}m,
      '\\1<cac:PartyIdentification><cbc:ID>B-2</cbc:ID></cac:PartyIdentification>'
    )

    assert_equal "B-1", Zugpferd::UBL::Reader.new.read(xml).buyer.identifier.value
  end

  def test_writes_payment_service_provider_identifier_in_the_account
    invoice = invoice_with_due_date
    invoice.payment_instructions.credit_transfers.first.account_id = "DE89370400440532013000"
    invoice.payment_instructions.credit_transfers.first.account_name = "Seller Clearing"
    invoice.payment_instructions.credit_transfers.first.payment_service_provider_id = "COBADEFFXXX"
    account = write(invoice).at_xpath("/ubl:Invoice/cac:PaymentMeans/cac:PayeeFinancialAccount", UBL_NS)

    assert_equal %w[ID Name FinancialInstitutionBranch], account.element_children.map(&:name)
    assert_equal "COBADEFFXXX", xpath_text(account, "cac:FinancialInstitutionBranch/cbc:ID")
  end

  def test_payment_service_provider_identifier_survives_roundtrip
    invoice = invoice_with_due_date
    invoice.payment_instructions.credit_transfers.first.account_id = "DE89370400440532013000"
    invoice.payment_instructions.credit_transfers.first.payment_service_provider_id = "COBADEFFXXX"
    payment = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).payment_instructions

    assert_equal "DE89370400440532013000", payment.credit_transfers.first.account_id
    assert_equal "COBADEFFXXX", payment.credit_transfers.first.payment_service_provider_id
  end

  def test_payment_account_name_survives_roundtrip
    invoice = invoice_with_due_date
    invoice.payment_instructions.credit_transfers.first.account_id = "DE89370400440532013000"
    invoice.payment_instructions.credit_transfers.first.account_name = "Seller Clearing"
    payment = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).payment_instructions

    assert_equal "DE89370400440532013000", payment.credit_transfers.first.account_id
    assert_equal "Seller Clearing", payment.credit_transfers.first.account_name
  end

  def test_writes_debited_account_without_mandate_reference
    invoice = invoice_with_due_date
    invoice.payment_instructions.direct_debit = DirectDebit.new(debited_account_id: "DE02100100109307118603")
    mandate = write(invoice).at_xpath("/ubl:Invoice/cac:PaymentMeans/cac:PaymentMandate", UBL_NS)

    assert_equal %w[PayerFinancialAccount], mandate.element_children.map(&:name)
    assert_equal "DE02100100109307118603", xpath_text(mandate, "cac:PayerFinancialAccount/cbc:ID")
  end

  def test_debited_account_without_mandate_reference_survives_roundtrip
    invoice = invoice_with_due_date
    invoice.payment_instructions.direct_debit = DirectDebit.new(debited_account_id: "DE02100100109307118603")
    debit = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).payment_instructions.direct_debit

    assert_equal "DE02100100109307118603", debit.debited_account_id
    assert_nil debit.mandate_reference
  end

  def test_debited_account_with_mandate_reference_survives_roundtrip
    invoice = invoice_with_due_date
    invoice.payment_instructions.direct_debit = DirectDebit.new(mandate_reference: "MANDATE-1",
      debited_account_id: "DE02100100109307118603")
    debit = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).payment_instructions.direct_debit

    assert_equal "MANDATE-1", debit.mandate_reference
    assert_equal "DE02100100109307118603", debit.debited_account_id
  end

  def test_omits_payment_mandate_without_mandate_reference_and_debited_account
    assert_nil write(invoice_with_due_date).at_xpath("//cac:PaymentMandate", UBL_NS)
  end

  def test_writes_payment_terms_without_payment_instructions
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    doc = write(invoice)

    assert_equal "Zahlbar in 14 Tagen", xpath_text(doc, "/ubl:Invoice/cac:PaymentTerms/cbc:Note")
    assert_empty doc.xpath("/ubl:Invoice/cac:PaymentMeans", UBL_NS)
  end

  def test_writes_payment_terms_after_the_payment_means
    invoice = invoice_with_due_date
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    doc = write(invoice)
    names = doc.root.element_children.map(&:name)

    assert_equal "Zahlbar in 14 Tagen", xpath_text(doc, "/ubl:Invoice/cac:PaymentTerms/cbc:Note")
    assert_equal names.index("PaymentMeans") + 1, names.index("PaymentTerms")
  end

  def test_payment_terms_without_payment_instructions_survive_roundtrip
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal "Zahlbar in 14 Tagen", read.payment_terms
    assert_nil read.payment_instructions
  end

  def test_writes_deliver_to_address_after_delivery_date
    delivery = write(invoice_with_deliver_to_address).at_xpath("/ubl:Invoice/cac:Delivery", UBL_NS)
    address = delivery.at_xpath("cac:DeliveryLocation/cac:Address", UBL_NS)

    assert_equal %w[ActualDeliveryDate DeliveryLocation], delivery.element_children.map(&:name)
    assert_equal %w[StreetName CityName PostalZone Country], address.element_children.map(&:name)
    assert_equal "Lagerstr. 1", xpath_text(address, "cbc:StreetName")
    assert_equal "Wien", xpath_text(address, "cbc:CityName")
    assert_equal "1100", xpath_text(address, "cbc:PostalZone")
    assert_equal "AT", xpath_text(address, "cac:Country/cbc:IdentificationCode")
  end

  def test_writes_delivery_with_deliver_to_address_only
    invoice = invoice_with_deliver_to_address
    invoice.delivery.actual_delivery_date = nil
    delivery = write(invoice).at_xpath("/ubl:Invoice/cac:Delivery", UBL_NS)

    assert_equal %w[DeliveryLocation], delivery.element_children.map(&:name)
  end

  def test_omits_delivery_without_date_and_deliver_to_address
    assert_nil write(invoice_with_period).at_xpath("/ubl:Invoice/cac:Delivery", UBL_NS)
  end

  def test_deliver_to_address_survives_roundtrip
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_deliver_to_address)
    address = Zugpferd::UBL::Reader.new.read(xml).delivery.deliver_to_address

    assert_equal "Lagerstr. 1", address.street_name
    assert_equal "Wien", address.city_name
    assert_equal "1100", address.postal_zone
    assert_equal "AT", address.country_code
  end

  def test_writes_invoicing_period
    doc = write(invoice_with_period)

    assert_equal "2024-06-01", xpath_text(doc, "/ubl:Invoice/cac:InvoicePeriod/cbc:StartDate")
    assert_equal "2024-06-30", xpath_text(doc, "/ubl:Invoice/cac:InvoicePeriod/cbc:EndDate")
  end

  def test_writes_invoicing_period_after_buyer_reference
    names = write(invoice_with_period).root.element_children.map(&:name)

    assert_equal names.index("BuyerReference") + 1, names.index("InvoicePeriod")
  end

  def test_writes_buyer_accounting_reference_before_buyer_reference
    invoice = invoice_with_period
    invoice.buyer_accounting_reference = "4217:65000"
    doc = write(invoice)
    names = doc.root.element_children.map(&:name)

    assert_equal "4217:65000", xpath_text(doc, "/ubl:Invoice/cbc:AccountingCost")
    assert_equal %w[DocumentCurrencyCode AccountingCost BuyerReference],
      names[names.index("DocumentCurrencyCode"), 3]
  end

  def test_omits_buyer_accounting_reference_when_not_set
    assert_nil write(invoice_with_period).at_xpath("/ubl:Invoice/cbc:AccountingCost", UBL_NS)
  end

  def test_buyer_accounting_reference_survives_roundtrip
    invoice = invoice_with_period
    invoice.buyer_accounting_reference = "4217:65000"
    credit_note = credit_note_with_due_date
    credit_note.buyer_accounting_reference = "4217:66000"

    assert_equal "4217:65000", Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).buyer_accounting_reference
    assert_equal "4217:66000", Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(credit_note)).buyer_accounting_reference
  end

  def test_writes_invoicing_period_in_credit_note
    credit_note = CreditNote.new(number: "GS-1", issue_date: Date.new(2024, 6, 15))
    credit_note.delivery = Delivery.new(invoicing_period: InvoicingPeriod.new(start_date: Date.new(2024, 6, 1)))

    doc = parse_xml(Zugpferd::UBL::Writer.new.write(credit_note))

    assert_equal "2024-06-01", xpath_text(doc, "/*/cac:InvoicePeriod/cbc:StartDate")
    assert_nil doc.at_xpath("/*/cac:InvoicePeriod/cbc:EndDate", UBL_NS)
  end

  def test_omits_invoicing_period_without_dates
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))

    assert_nil write(invoice).at_xpath("//cac:InvoicePeriod", UBL_NS)
  end

  def test_invoicing_period_survives_roundtrip
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_period)
    read = Zugpferd::UBL::Reader.new.read(xml)

    assert_equal Date.new(2024, 6, 1), read.delivery.invoicing_period.start_date
    assert_equal Date.new(2024, 6, 30), read.delivery.invoicing_period.end_date
  end

  def test_writes_due_date_of_invoice_as_due_date
    doc = write(invoice_with_due_date)

    assert_equal "2024-06-29", xpath_text(doc, "/ubl:Invoice/cbc:DueDate")
    assert_nil doc.at_xpath("//cac:PaymentMeans/cbc:PaymentDueDate", UBL_NS)
  end

  def test_writes_due_date_of_credit_note_as_payment_due_date
    doc = write(credit_note_with_due_date)

    assert_nil doc.at_xpath("/*/cbc:DueDate", UBL_NS)
    assert_equal %w[PaymentMeansCode PaymentDueDate],
      doc.at_xpath("/*/cac:PaymentMeans", UBL_NS).element_children.map(&:name)
    assert_equal "2024-06-29", xpath_text(doc, "/*/cac:PaymentMeans/cbc:PaymentDueDate")
  end

  def test_credit_note_due_date_survives_roundtrip
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(credit_note_with_due_date))

    assert_equal Date.new(2024, 6, 29), read.due_date
  end

  def test_invoice_due_date_survives_roundtrip
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice_with_due_date))

    assert_equal Date.new(2024, 6, 29), read.due_date
  end

  def test_writes_legal_form_of_seller
    doc = write(invoice_with_legal_forms)

    assert_equal "Handelsregister Bremen HRB 1", xpath_text(doc, "//cac:AccountingSupplierParty//cbc:CompanyLegalForm")
  end

  def test_ignores_legal_form_of_buyer_when_reading
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_legal_forms).sub(
      %r{(<cac:AccountingCustomerParty>.*?)(</cac:PartyLegalEntity>)}m,
      '\\1<cbc:CompanyLegalForm>AG</cbc:CompanyLegalForm>\\2'
    )
    read = Zugpferd::UBL::Reader.new.read(xml)

    refute_includes read.buyer.to_h.values, "AG"
    assert_equal "Handelsregister Bremen HRB 1", read.seller.legal_form
  end

  def test_writes_purchase_order_reference
    doc = write(invoice_with_order_reference)

    assert_equal "PO-4711", xpath_text(doc, "/ubl:Invoice/cac:OrderReference/cbc:ID")
  end

  def test_writes_purchase_order_reference_after_invoicing_period
    names = write(invoice_with_order_reference).root.element_children.map(&:name)

    assert_equal names.index("InvoicePeriod") + 1, names.index("OrderReference")
  end

  def test_writes_purchase_order_reference_in_credit_note
    credit_note = CreditNote.new(number: "GS-1", issue_date: Date.new(2024, 6, 15))
    credit_note.purchase_order_reference = "PO-4711"

    doc = parse_xml(Zugpferd::UBL::Writer.new.write(credit_note))

    assert_equal "PO-4711", xpath_text(doc, "/*/cac:OrderReference/cbc:ID")
  end

  def test_omits_purchase_order_reference_when_not_set
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))

    assert_nil write(invoice).at_xpath("//cac:OrderReference", UBL_NS)
  end

  def test_purchase_order_reference_survives_roundtrip
    xml = Zugpferd::UBL::Writer.new.write(invoice_with_order_reference)

    assert_equal "PO-4711", Zugpferd::UBL::Reader.new.read(xml).purchase_order_reference
  end

  def test_reads_purchase_order_reference_na_as_nil
    invoice = invoice_with_period
    invoice.seller_order_reference = "SO-67890"
    doc = write(invoice)
    read = Zugpferd::UBL::Reader.new.read(doc.to_xml)

    assert_equal "NA", xpath_text(doc, "/ubl:Invoice/cac:OrderReference/cbc:ID")
    assert_nil read.purchase_order_reference
    assert_equal "SO-67890", read.seller_order_reference
  end

  def test_writes_project_reference_before_supplier
    invoice = invoice_with_order_reference
    invoice.contract_reference = "C-98765"
    invoice.project_reference = "PROJ-1"
    invoice.seller = Seller.new(name: "Seller GmbH")
    doc = write(invoice)
    names = doc.root.element_children.map(&:name)

    assert_equal "PROJ-1", xpath_text(doc, "/ubl:Invoice/cac:ProjectReference/cbc:ID")
    assert_equal %w[ContractDocumentReference ProjectReference AccountingSupplierParty],
      names[names.index("ContractDocumentReference"), 3]
  end

  def test_writes_project_reference_of_credit_note_as_additional_document_reference
    credit_note = credit_note_with_due_date
    credit_note.project_reference = "PROJ-1"
    ref = write(credit_note).at_xpath("/*/cac:AdditionalDocumentReference", UBL_NS)

    assert_equal %w[ID DocumentTypeCode], ref.element_children.map(&:name)
    assert_equal "PROJ-1", xpath_text(ref, "cbc:ID")
    assert_equal "50", xpath_text(ref, "cbc:DocumentTypeCode")
  end

  def test_project_reference_survives_roundtrip
    invoice = invoice_with_period
    invoice.project_reference = "PROJ-1"
    credit_note = credit_note_with_due_date
    credit_note.project_reference = "PROJ-2"

    assert_equal "PROJ-1", Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).project_reference
    assert_equal "PROJ-2", Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(credit_note)).project_reference
  end

  def test_contract_and_seller_order_reference_survive_roundtrip
    invoice = invoice_with_order_reference
    invoice.contract_reference = "C-98765"
    invoice.seller_order_reference = "SO-67890"
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal "PO-4711", read.purchase_order_reference
    assert_equal "C-98765", read.contract_reference
    assert_equal "SO-67890", read.seller_order_reference
  end

  def test_writes_price_base_quantity_after_price_amount
    price = write(build_document(Invoice, line_with_price(base_quantity: BigDecimal(100), base_quantity_unit_code: "C62")))
      .at_xpath("/ubl:Invoice/cac:InvoiceLine/cac:Price", UBL_NS)

    assert_equal %w[PriceAmount BaseQuantity], price.element_children.map(&:name)
    assert_equal "100", xpath_text(price, "cbc:BaseQuantity")
    assert_equal "C62", price.at_xpath("cbc:BaseQuantity", UBL_NS)["unitCode"]
  end

  def test_omits_price_base_quantity_by_default
    price = write(build_document(Invoice, line_with_price)).at_xpath("//cac:Price", UBL_NS)

    assert_equal %w[PriceAmount], price.element_children.map(&:name)
  end

  def test_price_base_quantity_survives_roundtrip
    line = line_with_price(base_quantity: BigDecimal(100), base_quantity_unit_code: "C62")
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(build_document(Invoice, line)))
    price = read.line_items.first.price

    assert_equal BigDecimal(100), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_writes_line_item_period_before_item
    doc = write(build_document(Invoice, line_with_period))
    line = doc.at_xpath("/ubl:Invoice/cac:InvoiceLine", UBL_NS)

    assert_equal "2024-06-01", xpath_text(line, "cac:InvoicePeriod/cbc:StartDate")
    assert_equal "2024-06-30", xpath_text(line, "cac:InvoicePeriod/cbc:EndDate")
    assert_equal %w[ID InvoicedQuantity LineExtensionAmount InvoicePeriod Item],
      line.element_children.map(&:name)
  end

  def test_writes_line_item_period_in_credit_note
    line = line_with_period
    line.period_end_date = nil
    doc = write(build_document(CreditNote, line))

    assert_equal "2024-06-01", xpath_text(doc, "/*/cac:CreditNoteLine/cac:InvoicePeriod/cbc:StartDate")
    assert_nil doc.at_xpath("/*/cac:CreditNoteLine/cac:InvoicePeriod/cbc:EndDate", UBL_NS)
  end

  def test_omits_line_item_period_without_dates
    line = line_with_period
    line.period_start_date = line.period_end_date = nil

    assert_nil write(build_document(Invoice, line)).at_xpath("//cac:InvoicePeriod", UBL_NS)
  end

  def test_line_item_period_survives_roundtrip
    xml = Zugpferd::UBL::Writer.new.write(build_document(Invoice, line_with_period))
    read = Zugpferd::UBL::Reader.new.read(xml).line_items.first

    assert_equal Date.new(2024, 6, 1), read.period_start_date
    assert_equal Date.new(2024, 6, 30), read.period_end_date
  end

  def test_writes_line_object_identifier_after_period
    line = line_with_period
    line.object_identifier = "V-4711"
    line.object_identifier_scheme = "ABZ"
    node = write(build_document(Invoice, line)).at_xpath("/ubl:Invoice/cac:InvoiceLine", UBL_NS)
    ref = node.at_xpath("cac:DocumentReference", UBL_NS)

    assert_equal %w[ID InvoicedQuantity LineExtensionAmount InvoicePeriod DocumentReference Item],
      node.element_children.map(&:name)
    assert_equal %w[ID DocumentTypeCode], ref.element_children.map(&:name)
    assert_equal "V-4711", xpath_text(ref, "cbc:ID")
    assert_equal "ABZ", ref.at_xpath("cbc:ID", UBL_NS)["schemeID"]
    assert_equal "130", xpath_text(ref, "cbc:DocumentTypeCode")
  end

  def test_writes_line_object_identifier_without_scheme_in_credit_note
    line = line_with_period
    line.object_identifier = "V-4711"
    ref = write(build_document(CreditNote, line)).at_xpath("/*/cac:CreditNoteLine/cac:DocumentReference", UBL_NS)

    assert_equal "V-4711", xpath_text(ref, "cbc:ID")
    assert_nil ref.at_xpath("cbc:ID", UBL_NS)["schemeID"]
    assert_equal "130", xpath_text(ref, "cbc:DocumentTypeCode")
  end

  def test_omits_line_object_identifier_when_not_set
    assert_nil write(build_document(Invoice, line_with_period)).at_xpath("//cac:DocumentReference", UBL_NS)
  end

  def test_line_object_identifier_survives_roundtrip
    [Invoice, CreditNote].each do |klass|
      line = line_with_period
      line.object_identifier = "V-4711"
      line.object_identifier_scheme = "ABZ"
      read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(build_document(klass, line))).line_items.first

      assert_equal "V-4711", read.object_identifier, klass.name
      assert_equal "ABZ", read.object_identifier_scheme, klass.name
    end
  end

  def test_writes_preceding_invoices_after_invoice_period
    invoice = invoice_with_period
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: Date.new(2024, 5, 1))
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-00")
    doc = write(invoice)
    refs = doc.xpath("/ubl:Invoice/cac:BillingReference/cac:InvoiceDocumentReference", UBL_NS)

    assert_equal %w[RE-0 RE-00], refs.map { |r| xpath_text(r, "cbc:ID") }
    assert_equal "2024-05-01", xpath_text(refs.first, "cbc:IssueDate")
    assert_nil refs.last.at_xpath("cbc:IssueDate", UBL_NS)
    names = doc.root.element_children.map(&:name)
    assert_equal %w[InvoicePeriod BillingReference BillingReference],
      names[names.index("InvoicePeriod"), 3]
  end

  def test_omits_billing_reference_without_preceding_invoices
    assert_nil write(invoice_with_period).at_xpath("//cac:BillingReference", UBL_NS)
  end

  def test_preceding_invoices_survive_roundtrip
    invoice = invoice_with_period
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: Date.new(2024, 5, 1))
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-00")
    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice)).preceding_invoices

    assert_equal %w[RE-0 RE-00], read.map(&:number)
    assert_equal [Date.new(2024, 5, 1), nil], read.map(&:issue_date)
  end

  def test_writes_additional_document_with_embedded_attachment
    invoice = invoice_with_period
    invoice.project_reference = "PROJ-1"
    invoice.additional_documents << AdditionalDocument.new(
      id: "DOC-001",
      description: "Timesheet January",
      content: "%PDF-1.4\nhello",
      mime_code: "application/pdf",
      filename: "timesheet.pdf"
    )

    doc = write(invoice)
    names = doc.root.element_children.map(&:name)
    assert_operator names.index("AdditionalDocumentReference"), :<, names.index("ProjectReference")

    ref = doc.at_xpath("/ubl:Invoice/cac:AdditionalDocumentReference", UBL_NS)
    assert_equal "DOC-001", xpath_text(ref, "cbc:ID")
    assert_equal "Timesheet January", xpath_text(ref, "cbc:DocumentDescription")

    binary = ref.at_xpath("cac:Attachment/cbc:EmbeddedDocumentBinaryObject", UBL_NS)
    assert_equal "application/pdf", binary["mimeCode"]
    assert_equal "timesheet.pdf", binary["filename"]
    assert_equal "%PDF-1.4\nhello", binary.text.unpack1("m0")
  end

  def test_writes_additional_document_with_external_uri
    invoice = invoice_with_period
    invoice.additional_documents << AdditionalDocument.new(
      id: "DOC-002",
      external_uri: "https://example.com/spec.pdf"
    )

    ref = write(invoice).at_xpath("/ubl:Invoice/cac:AdditionalDocumentReference", UBL_NS)
    assert_equal "DOC-002", xpath_text(ref, "cbc:ID")
    assert_equal "https://example.com/spec.pdf", xpath_text(ref, "cac:Attachment/cac:ExternalReference/cbc:URI")
    assert_nil ref.at_xpath("cac:Attachment/cbc:EmbeddedDocumentBinaryObject", UBL_NS)
  end

  def test_additional_documents_survive_roundtrip_on_invoice_and_credit_note
    attachment = AdditionalDocument.new(
      id: "DOC-001",
      description: "Timesheet",
      content: "%PDF-1.4\nbinary\x00data".b,
      mime_code: "application/pdf",
      filename: "timesheet.pdf"
    )
    external = AdditionalDocument.new(
      id: "DOC-002",
      external_uri: "https://example.com/report.pdf"
    )

    credit_note = credit_note_with_due_date
    credit_note.project_reference = "PROJ-4711"
    credit_note.additional_documents.concat([attachment, external])

    read = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(credit_note))

    assert_equal "PROJ-4711", read.project_reference
    assert_equal 2, read.additional_documents.size

    first, second = read.additional_documents
    assert_equal "DOC-001", first.id
    assert_equal "Timesheet", first.description
    assert_equal "%PDF-1.4\nbinary\x00data".b, first.content
    assert_equal "application/pdf", first.mime_code
    assert_equal "timesheet.pdf", first.filename
    assert_nil first.external_uri

    assert_equal "DOC-002", second.id
    assert_equal "https://example.com/report.pdf", second.external_uri
    assert_nil second.content
  end

  private

  def invoice_with_seller_tax_ids
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.seller = Seller.new(
      name: "Seller GmbH", vat_identifier: "DE123456789", tax_registration_identifier: "201/113/40209"
    )
    invoice
  end

  def line_with_period
    LineItem.new(
      id: "1", invoiced_quantity: "1", unit_code: "C62", line_extension_amount: "10",
      period_start_date: Date.new(2024, 6, 1), period_end_date: Date.new(2024, 6, 30),
      item: Item.new(name: "Widget")
    )
  end

  def build_document(klass, line)
    document = klass.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    document.line_items << line
    document
  end

  def line_with_price(**price_attributes)
    LineItem.new(
      id: "1", invoiced_quantity: "1", unit_code: "C62", line_extension_amount: "10",
      item: Item.new(name: "Widget"), price: Price.new(amount: "10", **price_attributes)
    )
  end

  def invoice_with_period
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.buyer_reference = "04011000-12345-34"
    invoice.delivery = Delivery.new(
      invoicing_period: InvoicingPeriod.new(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
    )
    invoice
  end

  def invoice_with_deliver_to_address
    invoice = invoice_with_period
    invoice.delivery.actual_delivery_date = Date.new(2024, 6, 10)
    invoice.delivery.deliver_to_address = DeliverToAddress.new(
      street_name: "Lagerstr. 1", city_name: "Wien", postal_zone: "1100", country_code: "AT"
    )
    invoice
  end

  def invoice_with_order_reference
    invoice = invoice_with_period
    invoice.purchase_order_reference = "PO-4711"
    invoice
  end

  def write(document)
    parse_xml(Zugpferd::UBL::Writer.new.write(document))
  end

  def invoice_with_due_date
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15), due_date: Date.new(2024, 6, 29))
    invoice.payment_instructions = PaymentInstructions.new(payment_means_code: "58",
      credit_transfers: [CreditTransfer.new])
    invoice
  end

  def credit_note_with_due_date
    credit_note = CreditNote.new(number: "GS-1", issue_date: Date.new(2024, 6, 15), due_date: Date.new(2024, 6, 29))
    credit_note.payment_instructions = PaymentInstructions.new(payment_means_code: "58")
    credit_note
  end

  def invoice_with_legal_forms
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.seller = Seller.new(name: "Seller GmbH", legal_form: "Handelsregister Bremen HRB 1")
    invoice.buyer = Buyer.new(name: "Buyer AG")
    invoice
  end
end
