require "test_helper"

class CIIWriterTest < Minitest::Test
  include XmlHelper
  include Zugpferd::Model

  SETTLEMENT = "//rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement".freeze
  SELLER = "//ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty".freeze
  LINE = "//rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem".freeze

  # XML 1.0 allows no control characters but tab, line feed and carriage
  # return. A vertical tab and a form feed are line breaks of Word
  def test_cleans_the_characters_that_xml_does_not_allow
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15),
      notes: [InvoiceNote.new(content: "Zeile 1\vZeile 2\fZeile 3\u0000\u0002 \tä€\u{1F600}\uFFFE")])
    invoice.line_items << LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C\u000262", line_extension_amount: 10)
    xml = Zugpferd::CII::Writer.new.write(invoice)
    doc = Nokogiri::XML(xml) { |config| config.strict }

    assert_equal "Zeile 1\nZeile 2\nZeile 3 \tä€\u{1F600}", doc.at_xpath("//ram:IncludedNote/ram:Content", CII_NS).text
    assert_equal "C62", doc.at_xpath("//ram:BilledQuantity/@unitCode", CII_NS).text
  end

  def test_raises_for_a_text_that_is_no_valid_utf8
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15), notes: [InvoiceNote.new(content: "M\xFCller")])

    error = assert_raises(ArgumentError) { Zugpferd::CII::Writer.new.write(invoice) }
    assert_equal "Cannot write Content: its text is no valid UTF-8", error.message
  end

  def test_writes_cross_industry_invoice_root_with_namespaces
    root = write(minimal_invoice).root

    assert_equal "CrossIndustryInvoice", root.name
    assert_equal CII_NS["rsm"], root.namespace.href
    assert_equal "urn:un:unece:uncefact:data:standard:QualifiedDataType:100", root.namespaces["xmlns:qdt"]
  end

  def test_writes_exchanged_document
    doc = write(minimal_invoice)

    assert_equal "RE-1", text(doc, "//rsm:ExchangedDocument/ram:ID")
    assert_equal "380", text(doc, "//rsm:ExchangedDocument/ram:TypeCode")
    date = doc.at_xpath("//rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString", CII_NS)
    assert_equal "20240615", date.text
    assert_equal "102", date["format"]
  end

  def test_writes_type_code_of_credit_note
    credit_note = CreditNote.new(number: "GS-1", issue_date: Date.new(2024, 6, 15))

    assert_equal "381", text(write(credit_note), "//rsm:ExchangedDocument/ram:TypeCode")
  end

  def test_writes_note
    invoice = minimal_invoice
    invoice.notes << InvoiceNote.new(content: "Thanks")

    assert_equal "Thanks", text(write(invoice), "//rsm:ExchangedDocument/ram:IncludedNote/ram:Content")
  end

  def test_omits_note_when_not_set
    assert_nil write(minimal_invoice).at_xpath("//ram:IncludedNote", CII_NS)
  end

  def test_writes_document_context
    invoice = minimal_invoice
    invoice.profile_id = "urn:fdc:peppol.eu:2017:poacc:billing:01:1.0"
    invoice.customization_id = "urn:cen.eu:en16931:2017"
    doc = write(invoice)

    assert_equal "urn:fdc:peppol.eu:2017:poacc:billing:01:1.0",
      text(doc, "//rsm:ExchangedDocumentContext/ram:BusinessProcessSpecifiedDocumentContextParameter/ram:ID")
    assert_equal "urn:cen.eu:en16931:2017",
      text(doc, "//rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID")
  end

  def test_writes_empty_document_context_when_ids_not_set
    context = write(minimal_invoice).at_xpath("//rsm:ExchangedDocumentContext", CII_NS)

    assert_empty context.element_children
  end

  def test_writes_transaction_parts_in_order
    transaction = write(full_invoice).at_xpath("//rsm:SupplyChainTradeTransaction", CII_NS)

    assert_equal %w[
      IncludedSupplyChainTradeLineItem ApplicableHeaderTradeAgreement
      ApplicableHeaderTradeDelivery ApplicableHeaderTradeSettlement
    ], child_names(transaction)
  end

  def test_writes_buyer_reference
    assert_equal "04011000-12345-34",
      text(write(full_invoice), "//ram:ApplicableHeaderTradeAgreement/ram:BuyerReference")
  end

  def test_writes_purchase_order_reference
    invoice = full_invoice
    invoice.purchase_order_reference = "PO-4711"

    assert_equal "PO-4711", text(
      write(invoice),
      "//ram:ApplicableHeaderTradeAgreement/ram:BuyerOrderReferencedDocument/ram:IssuerAssignedID"
    )
  end

  def test_writes_purchase_order_reference_after_buyer
    invoice = full_invoice
    invoice.purchase_order_reference = "PO-4711"
    agreement = write(invoice).at_xpath("//ram:ApplicableHeaderTradeAgreement", CII_NS)

    assert_equal %w[BuyerReference SellerTradeParty BuyerTradeParty BuyerOrderReferencedDocument],
      child_names(agreement)
  end

  def test_omits_purchase_order_reference_when_not_set
    assert_nil write(full_invoice).at_xpath("//ram:BuyerOrderReferencedDocument", CII_NS)
  end

  def test_purchase_order_reference_survives_roundtrip
    invoice = full_invoice
    invoice.purchase_order_reference = "PO-4711"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal "PO-4711", read.purchase_order_reference
  end

  def test_writes_project_reference_after_contract_reference
    invoice = full_invoice
    invoice.contract_reference = "C-98765"
    invoice.project_reference = "PROJ-1"
    agreement = write(invoice).at_xpath("//ram:ApplicableHeaderTradeAgreement", CII_NS)
    project = agreement.at_xpath("ram:SpecifiedProcuringProject", CII_NS)

    assert_equal %w[ContractReferencedDocument SpecifiedProcuringProject], child_names(agreement).last(2)
    assert_equal %w[ID Name], child_names(project)
    assert_equal "PROJ-1", text(project, "ram:ID")
    assert_equal "Project reference", text(project, "ram:Name")
  end

  def test_omits_project_reference_when_not_set
    assert_nil write(full_invoice).at_xpath("//ram:SpecifiedProcuringProject", CII_NS)
  end

  def test_project_reference_survives_roundtrip
    invoice = full_invoice
    invoice.project_reference = "PROJ-1"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal "PROJ-1", read.project_reference
  end

  def test_contract_and_seller_order_reference_survive_roundtrip
    invoice = full_invoice
    invoice.contract_reference = "C-98765"
    invoice.seller_order_reference = "SO-67890"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal "C-98765", read.contract_reference
    assert_equal "SO-67890", read.seller_order_reference
  end

  def test_writes_party_elements_in_order
    seller = write(full_invoice).at_xpath(SELLER, CII_NS)

    assert_equal %w[
      ID GlobalID Name Description SpecifiedLegalOrganization DefinedTradeContact
      PostalTradeAddress URIUniversalCommunication SpecifiedTaxRegistration
    ], child_names(seller)
  end

  def test_writes_party_values
    doc = write(full_invoice)

    assert_equal "S-1", text(doc, "#{SELLER}/ram:ID")
    global_id = doc.at_xpath("#{SELLER}/ram:GlobalID", CII_NS)
    assert_equal "4000001123452", global_id.text
    assert_equal "0088", global_id["schemeID"]
    assert_equal "Seller GmbH", text(doc, "#{SELLER}/ram:Name")
    assert_equal "GmbH", text(doc, "#{SELLER}/ram:Description")
    assert_equal "HRB 1234", text(doc, "#{SELLER}/ram:SpecifiedLegalOrganization/ram:ID")
    assert_equal "Seller", text(doc, "#{SELLER}/ram:SpecifiedLegalOrganization/ram:TradingBusinessName")
    assert_equal "DE123456789", text(doc, "#{SELLER}/ram:SpecifiedTaxRegistration/ram:ID")
    assert_equal "VA", doc.at_xpath("#{SELLER}/ram:SpecifiedTaxRegistration/ram:ID", CII_NS)["schemeID"]
  end

  def test_writes_seller_tax_registration_identifier
    invoice = full_invoice
    invoice.seller.tax_registration_identifier = "201/113/40209"
    ids = write(invoice).xpath("#{SELLER}/ram:SpecifiedTaxRegistration/ram:ID", CII_NS)

    assert_equal %w[DE123456789 201/113/40209], ids.map(&:text)
    assert_equal %w[VA FC], ids.map { |id| id["schemeID"] }
  end

  def test_omits_tax_registration_identifier_by_default
    ids = write(full_invoice).xpath("#{SELLER}/ram:SpecifiedTaxRegistration/ram:ID", CII_NS)

    assert_equal %w[VA], ids.map { |id| id["schemeID"] }
  end

  def test_seller_tax_registration_identifier_survives_roundtrip
    invoice = full_invoice
    invoice.seller.tax_registration_identifier = "201/113/40209"
    seller = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).seller

    assert_equal "201/113/40209", seller.tax_registration_identifier
    assert_equal "DE123456789", seller.vat_identifier
  end

  def test_writes_every_id_before_the_first_global_id_as_the_schema_demands
    invoice = minimal_invoice
    invoice.seller = Seller.new(name: "Seller GmbH", identifiers: [
      Identifier.new(value: "4000001123452", scheme: "0088"), Identifier.new(value: "S-1"),
      Identifier.new(value: "123456789", scheme: "0060"), Identifier.new(value: "S-2")
    ])
    seller = write(invoice).at_xpath(SELLER, CII_NS)

    assert_equal %w[ID ID GlobalID GlobalID Name], child_names(seller)
    assert_equal %w[S-1 S-2 4000001123452 123456789], seller.element_children.first(4).map(&:text)
    assert_equal [nil, nil, "0088", "0060"], seller.element_children.first(4).map { |id| id["schemeID"] }
  end

  def test_seller_identifiers_survive_roundtrip
    invoice = full_invoice
    invoice.seller = Seller.new(name: "Seller GmbH", identifiers: [
      Identifier.new(value: "S-1"), Identifier.new(value: "4000001123452", scheme: "0088")
    ])
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).seller

    assert_equal [["S-1", nil], ["4000001123452", "0088"]], read.identifiers.map { |id| [id.value, id.scheme] }
  end

  def test_writes_buyer_identifier_with_scheme_as_global_id
    invoice = minimal_invoice
    invoice.buyer = Buyer.new(name: "Buyer AG", identifier: Identifier.new(value: "4000001987658", scheme: "0088"))
    buyer = write(invoice).at_xpath("//ram:BuyerTradeParty", CII_NS)

    assert_equal %w[GlobalID Name], child_names(buyer)
    assert_equal "0088", buyer.at_xpath("ram:GlobalID", CII_NS)["schemeID"]
  end

  def test_writes_buyer_identifier_without_scheme_as_id
    invoice = minimal_invoice
    invoice.buyer = Buyer.new(name: "Buyer AG", identifier: Identifier.new(value: "B-1"))
    buyer = write(invoice).at_xpath("//ram:BuyerTradeParty", CII_NS)

    assert_equal %w[ID Name], child_names(buyer)
    assert_equal "B-1", text(buyer, "ram:ID")
  end

  def test_buyer_identifier_and_electronic_address_survive_roundtrip
    invoice = full_invoice
    invoice.buyer.identifier = Identifier.new(value: "4000001987658", scheme: "0088")
    invoice.buyer.electronic_address = Identifier.new(value: "04011000-1234512345-06", scheme: "0204")
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).buyer

    assert_equal %w[4000001987658 0088], [read.identifier.value, read.identifier.scheme]
    assert_equal %w[04011000-1234512345-06 0204], [read.electronic_address.value, read.electronic_address.scheme]
  end

  def test_reads_the_first_of_several_buyer_identifiers_that_the_schema_allows
    xml = Zugpferd::CII::Writer.new.write(full_invoice).sub(
      "<ram:BuyerTradeParty>",
      '<ram:BuyerTradeParty><ram:ID>B-1</ram:ID><ram:GlobalID schemeID="0088">4000001987658</ram:GlobalID>'
    )

    assert_equal "B-1", Zugpferd::CII::Reader.new.read(xml).buyer.identifier.value
  end

  def test_ignores_tax_registration_identifier_of_buyer_when_reading
    invoice = full_invoice
    invoice.seller.tax_registration_identifier = "201/113/40209"
    xml = Zugpferd::CII::Writer.new.write(invoice).sub(
      "</ram:BuyerTradeParty>",
      '<ram:SpecifiedTaxRegistration><ram:ID schemeID="FC">99/999/99999</ram:ID></ram:SpecifiedTaxRegistration></ram:BuyerTradeParty>'
    )
    read = Zugpferd::CII::Reader.new.read(xml)

    refute_includes read.buyer.to_h.values, "99/999/99999"
    assert_equal "201/113/40209", read.seller.tax_registration_identifier
  end

  def test_writes_party_electronic_address_with_scheme
    uri = write(full_invoice).at_xpath("#{SELLER}/ram:URIUniversalCommunication/ram:URIID", CII_NS)

    assert_equal "seller@example.com", uri.text
    assert_equal "EM", uri["schemeID"]
  end

  def test_writes_party_contact
    contact = write(full_invoice).at_xpath("#{SELLER}/ram:DefinedTradeContact", CII_NS)

    assert_equal "Max Muster", text(contact, "ram:PersonName")
    assert_equal "+49 30 123", text(contact, "ram:TelephoneUniversalCommunication/ram:CompleteNumber")
    assert_equal "max@example.com", text(contact, "ram:EmailURIUniversalCommunication/ram:URIID")
  end

  def test_writes_postal_address_elements_in_order
    address = write(full_invoice).at_xpath("#{SELLER}/ram:PostalTradeAddress", CII_NS)

    assert_equal %w[PostcodeCode LineOne CityName CountryID], child_names(address)
    assert_equal %w[10115 Hauptstr.\ 1 Berlin DE], address.element_children.map(&:text)
  end

  def test_writes_minimal_party_with_name_only
    invoice = minimal_invoice
    invoice.buyer = Buyer.new(name: "Buyer AG")
    buyer = write(invoice).at_xpath("//ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty", CII_NS)

    assert_equal %w[Name], child_names(buyer)
  end

  def test_writes_empty_agreement_without_parties
    agreement = write(minimal_invoice).at_xpath("//ram:ApplicableHeaderTradeAgreement", CII_NS)

    assert_empty agreement.element_children
  end

  def test_writes_legal_form_of_seller
    assert_equal "GmbH", text(write(full_invoice), "//ram:SellerTradeParty/ram:Description")
  end

  def test_ignores_legal_form_of_buyer_when_reading
    xml = Zugpferd::CII::Writer.new.write(full_invoice).sub(
      "<ram:Name>Buyer AG</ram:Name>", "<ram:Name>Buyer AG</ram:Name><ram:Description>AG</ram:Description>"
    )
    read = Zugpferd::CII::Reader.new.read(xml)

    refute_includes read.buyer.to_h.values, "AG"
    assert_equal "GmbH", read.seller.legal_form
  end

  def test_writes_delivery_date
    date = write(full_invoice).at_xpath(
      "//ram:ApplicableHeaderTradeDelivery/ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString",
      CII_NS
    )

    assert_equal "20240610", date.text
    assert_equal "102", date["format"]
  end

  def test_writes_empty_delivery_without_delivery_date
    delivery = write(minimal_invoice).at_xpath("//ram:ApplicableHeaderTradeDelivery", CII_NS)

    assert_empty delivery.element_children
  end

  def test_writes_deliver_to_address_before_delivery_date
    invoice = full_invoice
    invoice.delivery.deliver_to_address = deliver_to_address
    delivery = write(invoice).at_xpath("//ram:ApplicableHeaderTradeDelivery", CII_NS)
    address = delivery.at_xpath("ram:ShipToTradeParty/ram:PostalTradeAddress", CII_NS)

    assert_equal %w[ShipToTradeParty ActualDeliverySupplyChainEvent], child_names(delivery)
    assert_equal %w[PostcodeCode LineOne CityName CountryID], child_names(address)
    assert_equal "1100", text(address, "ram:PostcodeCode")
    assert_equal "Lagerstr. 1", text(address, "ram:LineOne")
    assert_equal "Wien", text(address, "ram:CityName")
    assert_equal "AT", text(address, "ram:CountryID")
  end

  def test_deliver_to_address_survives_roundtrip
    invoice = full_invoice
    invoice.delivery.deliver_to_address = deliver_to_address
    address = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).delivery.deliver_to_address

    assert_equal "Lagerstr. 1", address.street_name
    assert_equal "Wien", address.city_name
    assert_equal "1100", address.postal_zone
    assert_equal "AT", address.country_code
  end

  def test_reads_no_deliver_to_address_without_ship_to_party
    assert_nil Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(full_invoice)).delivery.deliver_to_address
  end

  def test_writes_invoicing_period
    invoice = minimal_invoice
    invoice.delivery = Delivery.new(invoicing_period: InvoicingPeriod.new(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30)))
    period = "#{SETTLEMENT}/ram:BillingSpecifiedPeriod"
    doc = write(invoice)

    start_date = doc.at_xpath("#{period}/ram:StartDateTime/udt:DateTimeString", CII_NS)
    end_date = doc.at_xpath("#{period}/ram:EndDateTime/udt:DateTimeString", CII_NS)
    assert_equal "20240601", start_date.text
    assert_equal "102", start_date["format"]
    assert_equal "20240630", end_date.text
    assert_equal "102", end_date["format"]
  end

  def test_writes_invoicing_period_with_only_start_date
    invoice = minimal_invoice
    invoice.delivery = Delivery.new(invoicing_period: InvoicingPeriod.new(start_date: Date.new(2024, 6, 1)))
    period = write(invoice).at_xpath("#{SETTLEMENT}/ram:BillingSpecifiedPeriod", CII_NS)

    assert_equal %w[StartDateTime], period.element_children.map(&:name)
  end

  def test_omits_invoicing_period_without_dates
    assert_nil write(minimal_invoice).at_xpath("#{SETTLEMENT}/ram:BillingSpecifiedPeriod", CII_NS)
  end

  def test_invoicing_period_survives_roundtrip
    invoice = full_invoice
    invoice.delivery.invoicing_period = InvoicingPeriod.new(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal Date.new(2024, 6, 1), read.delivery.invoicing_period.start_date
    assert_equal Date.new(2024, 6, 30), read.delivery.invoicing_period.end_date
  end

  def test_writes_preceding_invoice_after_monetary_summation
    invoice = full_invoice
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: Date.new(2024, 5, 1))
    settlement = write(invoice).at_xpath(SETTLEMENT, CII_NS)
    ref = settlement.at_xpath("ram:InvoiceReferencedDocument", CII_NS)
    date = ref.at_xpath("ram:FormattedIssueDateTime/qdt:DateTimeString", CII_NS.merge("qdt" => "urn:un:unece:uncefact:data:standard:QualifiedDataType:100"))

    assert_equal %w[SpecifiedTradeSettlementHeaderMonetarySummation InvoiceReferencedDocument],
      child_names(settlement).last(2)
    assert_equal "RE-0", text(ref, "ram:IssuerAssignedID")
    assert_equal "20240501", date.text
    assert_equal "102", date["format"]
  end

  def test_writes_buyer_accounting_reference_after_preceding_invoice
    invoice = full_invoice
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0")
    invoice.buyer_accounting_reference = "4217:65000"
    settlement = write(invoice).at_xpath(SETTLEMENT, CII_NS)

    assert_equal %w[InvoiceReferencedDocument ReceivableSpecifiedTradeAccountingAccount],
      child_names(settlement).last(2)
    assert_equal "4217:65000", text(settlement, "ram:ReceivableSpecifiedTradeAccountingAccount/ram:ID")
  end

  def test_omits_buyer_accounting_reference_when_not_set
    assert_nil write(full_invoice).at_xpath("//ram:ReceivableSpecifiedTradeAccountingAccount", CII_NS)
  end

  def test_buyer_accounting_reference_survives_roundtrip
    invoice = full_invoice
    invoice.buyer_accounting_reference = "4217:65000"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal "4217:65000", read.buyer_accounting_reference
  end

  def test_omits_preceding_invoice_without_references
    assert_nil write(minimal_invoice).at_xpath("#{SETTLEMENT}/ram:InvoiceReferencedDocument", CII_NS)
  end

  def test_preceding_invoice_survives_roundtrip
    invoice = full_invoice
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: Date.new(2024, 5, 1))
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).preceding_invoices

    assert_equal ["RE-0"], read.map(&:number)
    assert_equal [Date.new(2024, 5, 1)], read.map(&:issue_date)
  end

  def test_writes_settlement_elements_in_order
    settlement = write(full_invoice).at_xpath(SETTLEMENT, CII_NS)

    assert_equal %w[
      CreditorReferenceID PaymentReference InvoiceCurrencyCode SpecifiedTradeSettlementPaymentMeans
      ApplicableTradeTax SpecifiedTradeAllowanceCharge SpecifiedTradeAllowanceCharge
      SpecifiedTradePaymentTerms SpecifiedTradeSettlementHeaderMonetarySummation
    ], child_names(settlement)
  end

  def test_writes_invoicing_period_between_tax_and_allowances
    invoice = full_invoice
    invoice.delivery.invoicing_period = InvoicingPeriod.new(start_date: Date.new(2024, 6, 1))
    settlement = write(invoice).at_xpath(SETTLEMENT, CII_NS)

    assert_equal %w[
      CreditorReferenceID PaymentReference InvoiceCurrencyCode SpecifiedTradeSettlementPaymentMeans
      ApplicableTradeTax BillingSpecifiedPeriod SpecifiedTradeAllowanceCharge SpecifiedTradeAllowanceCharge
      SpecifiedTradePaymentTerms SpecifiedTradeSettlementHeaderMonetarySummation
    ], child_names(settlement)
  end

  def test_writes_settlement_references_and_currency
    doc = write(full_invoice)

    assert_equal "DE98ZZZ09999999999", text(doc, "#{SETTLEMENT}/ram:CreditorReferenceID")
    assert_equal "RE-1", text(doc, "#{SETTLEMENT}/ram:PaymentReference")
    assert_equal "EUR", text(doc, "#{SETTLEMENT}/ram:InvoiceCurrencyCode")
  end

  def test_writes_only_currency_in_minimal_settlement
    settlement = write(minimal_invoice).at_xpath(SETTLEMENT, CII_NS)

    assert_equal %w[InvoiceCurrencyCode], child_names(settlement)
  end

  def test_writes_payment_means
    means = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementPaymentMeans", CII_NS)

    assert_equal %w[
      TypeCode ApplicableTradeSettlementFinancialCard
      PayerPartyDebtorFinancialAccount PayeePartyCreditorFinancialAccount
    ], child_names(means)
    assert_equal "58", text(means, "ram:TypeCode")
    assert_equal "1234", text(means, "ram:ApplicableTradeSettlementFinancialCard/ram:ID")
    assert_equal "Max Muster", text(means, "ram:ApplicableTradeSettlementFinancialCard/ram:CardholderName")
    assert_equal "DE02100100109307118603", text(means, "ram:PayerPartyDebtorFinancialAccount/ram:IBANID")
    assert_equal "DE89370400440532013000", text(means, "ram:PayeePartyCreditorFinancialAccount/ram:IBANID")
  end

  def test_writes_payment_service_provider_identifier_after_the_account
    invoice = full_invoice
    invoice.payment_instructions.credit_transfers.first.payment_service_provider_id = "COBADEFFXXX"
    means = write(invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementPaymentMeans", CII_NS)

    assert_equal %w[PayeePartyCreditorFinancialAccount PayeeSpecifiedCreditorFinancialInstitution], child_names(means).last(2)
    assert_equal "COBADEFFXXX", text(means, "ram:PayeeSpecifiedCreditorFinancialInstitution/ram:BICID")
  end

  def test_payment_service_provider_identifier_survives_roundtrip
    invoice = full_invoice
    invoice.payment_instructions.credit_transfers.first.payment_service_provider_id = "COBADEFFXXX"
    payment = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).payment_instructions

    assert_equal "DE89370400440532013000", payment.credit_transfers.first.account_id
    assert_equal "COBADEFFXXX", payment.credit_transfers.first.payment_service_provider_id
  end

  def test_writes_what_has_the_form_of_an_iban_as_iban
    ["DE89370400440532013000", "DE89 3704 0044 0532 0130 00", "de89370400440532013000",
      "DE00370400440532013000", "NO9386011117947", "MT84MALT011000012345MTLCAST001S"].each do |iban|
      account = written_account(iban)

      assert_equal %w[IBANID AccountName], child_names(account), iban
      assert_equal iban, text(account, "ram:IBANID")
    end
  end

  def test_recognizes_an_iban_by_the_text_that_is_written
    assert_equal "DE89370400440532013000", text(written_account("DE89\u00023704\u000000440532013000"), "ram:IBANID")
    assert_equal "DE89370400440532013000", text(written_account("DE89370400440532013000".encode("UTF-16LE")), "ram:IBANID")
  end

  def test_names_the_account_that_is_no_valid_text
    error = assert_raises(ArgumentError) { written_account("DE89\xFF") }

    assert_equal "Cannot write the payment account identifier (BT-84): its text is no valid UTF-8", error.message
  end

  def test_writes_any_other_account_after_the_account_name
    ["0123456789", "12-3456-7890123-00", "GIRO 4711", "DE8937040044", "DEXX370400440532013000",
      "DE89#{"1" * 31}"].each do |other|
      account = written_account(other)

      assert_equal %w[AccountName ProprietaryID], child_names(account), other
      assert_equal other, text(account, "ram:ProprietaryID")
    end
  end

  def test_an_account_that_is_no_iban_survives_roundtrip
    invoice = full_invoice
    invoice.payment_instructions.credit_transfers.first.account_id = "0123456789"
    invoice.payment_instructions.credit_transfers.first.account_name = "Seller Clearing"
    invoice.payment_instructions.credit_transfers.first.payment_service_provider_id = "COBADEFFXXX"
    payment = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).payment_instructions

    assert_equal "0123456789", payment.credit_transfers.first.account_id
    assert_equal "Seller Clearing", payment.credit_transfers.first.account_name
    assert_equal "COBADEFFXXX", payment.credit_transfers.first.payment_service_provider_id
  end

  def test_payment_account_name_survives_roundtrip
    invoice = full_invoice
    invoice.payment_instructions.credit_transfers.first.account_name = "Seller Clearing"
    payment = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).payment_instructions

    assert_equal "DE89370400440532013000", payment.credit_transfers.first.account_id
    assert_equal "Seller Clearing", payment.credit_transfers.first.account_name
  end

  def test_writes_tax_subtotal
    tax = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:ApplicableTradeTax", CII_NS)

    assert_equal %w[CalculatedAmount TypeCode BasisAmount CategoryCode RateApplicablePercent], child_names(tax)
    assert_equal %w[19 VAT 100 S 19], tax.element_children.map(&:text)
  end

  def test_writes_tax_subtotal_exemption
    invoice = minimal_invoice
    invoice.tax_breakdown = TaxBreakdown.new(tax_amount: "0", currency_code: "EUR")
    invoice.tax_breakdown.subtotals << TaxSubtotal.new(
      taxable_amount: "100", tax_amount: "0", category_code: "E", currency_code: "EUR",
      exemption_reason: "Steuerbefreit", exemption_reason_code: "VATEX-EU-132"
    )
    tax = write(invoice).at_xpath("#{SETTLEMENT}/ram:ApplicableTradeTax", CII_NS)

    assert_equal %w[CalculatedAmount TypeCode ExemptionReason BasisAmount CategoryCode ExemptionReasonCode],
      child_names(tax)
    assert_equal "Steuerbefreit", text(tax, "ram:ExemptionReason")
    assert_equal "VATEX-EU-132", text(tax, "ram:ExemptionReasonCode")
  end

  def test_writes_document_level_allowance
    allowance = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge[1]", CII_NS)

    assert_equal %w[
      ChargeIndicator CalculationPercent BasisAmount ActualAmount ReasonCode Reason CategoryTradeTax
    ], child_names(allowance)
    assert_equal "false", text(allowance, "ram:ChargeIndicator/udt:Indicator")
    assert_equal "5", text(allowance, "ram:CalculationPercent")
    assert_equal "100", text(allowance, "ram:BasisAmount")
    assert_equal "5", text(allowance, "ram:ActualAmount")
    assert_equal "95", text(allowance, "ram:ReasonCode")
    assert_equal "Rabatt", text(allowance, "ram:Reason")
    assert_equal %w[VAT S 19], allowance.at_xpath("ram:CategoryTradeTax", CII_NS).element_children.map(&:text)
  end

  def test_writes_document_level_charge
    charge = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeAllowanceCharge[2]", CII_NS)

    assert_equal %w[ChargeIndicator ActualAmount], child_names(charge)
    assert_equal "true", text(charge, "ram:ChargeIndicator/udt:Indicator")
    assert_equal "5", text(charge, "ram:ActualAmount")
  end

  def test_writes_payment_terms
    terms = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradePaymentTerms", CII_NS)

    assert_equal %w[Description DueDateDateTime DirectDebitMandateID], child_names(terms)
    assert_equal "Zahlbar in 14 Tagen", text(terms, "ram:Description")
    assert_equal "20240629", text(terms, "ram:DueDateDateTime/udt:DateTimeString")
    assert_equal "MANDATE-1", text(terms, "ram:DirectDebitMandateID")
  end

  def test_writes_payment_terms_with_due_date_only
    invoice = minimal_invoice
    invoice.due_date = Date.new(2024, 6, 29)
    terms = write(invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradePaymentTerms", CII_NS)

    assert_equal %w[DueDateDateTime], child_names(terms)
  end

  def test_writes_payment_terms_without_payment_instructions
    invoice = minimal_invoice
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    settlement = write(invoice).at_xpath(SETTLEMENT, CII_NS)

    assert_equal %w[InvoiceCurrencyCode SpecifiedTradePaymentTerms], child_names(settlement)
    assert_equal "Zahlbar in 14 Tagen", text(settlement, "ram:SpecifiedTradePaymentTerms/ram:Description")
  end

  def test_payment_terms_without_payment_instructions_survive_roundtrip
    invoice = full_invoice
    invoice.payment_instructions = nil
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))

    assert_equal "Zahlbar in 14 Tagen", read.payment_terms
    assert_nil read.payment_instructions
  end

  def test_writes_monetary_summation
    summation = write(full_invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementHeaderMonetarySummation", CII_NS)

    assert_equal %w[
      LineTotalAmount ChargeTotalAmount AllowanceTotalAmount TaxBasisTotalAmount
      TaxTotalAmount GrandTotalAmount TotalPrepaidAmount DuePayableAmount
    ], child_names(summation)
    assert_equal %w[100 5 5 100 19 119 10 109], summation.element_children.map(&:text)
    assert_equal "EUR", summation.at_xpath("ram:TaxTotalAmount", CII_NS)["currencyID"]
  end

  def test_writes_rounding_amount
    invoice = full_invoice
    invoice.monetary_totals.payable_rounding_amount = BigDecimal("0.02")
    summation = write(invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementHeaderMonetarySummation", CII_NS)

    assert_equal "0.02", text(summation, "ram:RoundingAmount")
  end

  def test_writes_rounding_amount_before_grand_total
    invoice = full_invoice
    invoice.monetary_totals.payable_rounding_amount = BigDecimal("0.02")
    summation = write(invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementHeaderMonetarySummation", CII_NS)

    assert_equal %w[
      LineTotalAmount ChargeTotalAmount AllowanceTotalAmount TaxBasisTotalAmount
      TaxTotalAmount RoundingAmount GrandTotalAmount TotalPrepaidAmount DuePayableAmount
    ], child_names(summation)
  end

  def test_omits_tax_total_without_tax_breakdown
    invoice = minimal_invoice
    invoice.monetary_totals = MonetaryTotals.new(
      line_extension_amount: "100", tax_exclusive_amount: "100", tax_inclusive_amount: "100", payable_amount: "100"
    )
    summation = write(invoice).at_xpath("#{SETTLEMENT}/ram:SpecifiedTradeSettlementHeaderMonetarySummation", CII_NS)

    assert_equal %w[LineTotalAmount TaxBasisTotalAmount GrandTotalAmount DuePayableAmount], child_names(summation)
  end

  def test_writes_line_item_parts_in_order
    line = write(full_invoice).at_xpath(LINE, CII_NS)

    assert_equal %w[
      AssociatedDocumentLineDocument SpecifiedTradeProduct SpecifiedLineTradeAgreement
      SpecifiedLineTradeDelivery SpecifiedLineTradeSettlement
    ], child_names(line)
  end

  def test_writes_line_item_values
    line = write(full_invoice).at_xpath(LINE, CII_NS)

    assert_equal "1", text(line, "ram:AssociatedDocumentLineDocument/ram:LineID")
    assert_equal "Line note", text(line, "ram:AssociatedDocumentLineDocument/ram:IncludedNote/ram:Content")
    assert_equal %w[ART-1 Widget Blue\ widget], line.at_xpath("ram:SpecifiedTradeProduct", CII_NS).element_children.map(&:text)
    assert_equal "50", text(line, "ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount")
    assert_equal "100", text(line, "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount")
  end

  def test_writes_line_item_quantity_with_unit_code
    quantity = write(full_invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity", CII_NS)

    assert_equal "2", quantity.text
    assert_equal "H87", quantity["unitCode"]
  end

  def test_writes_price_base_quantity_after_charge_amount
    invoice = full_invoice
    invoice.line_items.first.price.base_quantity = BigDecimal(100)
    invoice.line_items.first.price.base_quantity_unit_code = "C62"
    price = write(invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice", CII_NS)

    assert_equal %w[ChargeAmount BasisQuantity], child_names(price)
    assert_equal "100", text(price, "ram:BasisQuantity")
    assert_equal "C62", price.at_xpath("ram:BasisQuantity", CII_NS)["unitCode"]
  end

  def test_writes_price_base_quantity_without_unit_code
    invoice = full_invoice
    invoice.line_items.first.price.base_quantity = BigDecimal(100)
    quantity = write(invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeAgreement//ram:BasisQuantity", CII_NS)

    assert_nil quantity["unitCode"]
  end

  def test_omits_price_base_quantity_by_default
    price = write(full_invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice", CII_NS)

    assert_equal %w[ChargeAmount], child_names(price)
  end

  def test_price_base_quantity_survives_roundtrip
    invoice = full_invoice
    invoice.line_items.first.price.base_quantity = BigDecimal(100)
    invoice.line_items.first.price.base_quantity_unit_code = "C62"
    price = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).line_items.first.price

    assert_equal BigDecimal(100), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_writes_line_item_tax
    tax = write(full_invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax", CII_NS)

    assert_equal %w[TypeCode CategoryCode RateApplicablePercent], child_names(tax)
    assert_equal %w[VAT S 19], tax.element_children.map(&:text)
  end

  def test_writes_line_object_identifier_after_line_summation
    invoice = full_invoice
    invoice.line_items.first.object_identifier = "V-4711"
    invoice.line_items.first.object_identifier_scheme = "ABZ"
    settlement = write(invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeSettlement", CII_NS)
    ref = settlement.at_xpath("ram:AdditionalReferencedDocument", CII_NS)

    assert_equal %w[SpecifiedTradeSettlementLineMonetarySummation AdditionalReferencedDocument],
      child_names(settlement).last(2)
    assert_equal %w[IssuerAssignedID TypeCode ReferenceTypeCode], child_names(ref)
    assert_equal %w[V-4711 130 ABZ], ref.element_children.map(&:text)
  end

  def test_writes_line_object_identifier_without_scheme
    invoice = full_invoice
    invoice.line_items.first.object_identifier = "V-4711"
    ref = write(invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeSettlement/ram:AdditionalReferencedDocument", CII_NS)

    assert_equal %w[IssuerAssignedID TypeCode], child_names(ref)
  end

  def test_omits_line_object_identifier_when_not_set
    assert_nil write(full_invoice).at_xpath("#{LINE}//ram:AdditionalReferencedDocument", CII_NS)
  end

  def test_line_object_identifier_survives_roundtrip
    invoice = full_invoice
    invoice.line_items.first.object_identifier = "V-4711"
    invoice.line_items.first.object_identifier_scheme = "ABZ"
    read = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).line_items.first

    assert_equal "V-4711", read.object_identifier
    assert_equal "ABZ", read.object_identifier_scheme
  end

  def test_writes_line_item_period
    invoice = full_invoice
    invoice.line_items.first.period_start_date = Date.new(2024, 6, 1)
    invoice.line_items.first.period_end_date = Date.new(2024, 6, 30)
    settlement = write(invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeSettlement", CII_NS)
    period = settlement.at_xpath("ram:BillingSpecifiedPeriod", CII_NS)

    assert_equal %w[ApplicableTradeTax BillingSpecifiedPeriod SpecifiedTradeSettlementLineMonetarySummation],
      child_names(settlement)
    assert_equal %w[20240601 20240630], period.xpath(".//udt:DateTimeString", CII_NS).map(&:text)
    assert_equal %w[102 102], period.xpath(".//udt:DateTimeString", CII_NS).map { |n| n["format"] }
  end

  def test_omits_line_item_period_without_dates
    assert_nil write(full_invoice).at_xpath("#{LINE}/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod", CII_NS)
  end

  def test_line_item_period_survives_roundtrip
    invoice = full_invoice
    invoice.line_items.first.period_start_date = Date.new(2024, 6, 1)
    invoice.line_items.first.period_end_date = Date.new(2024, 6, 30)
    line = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).line_items.first

    assert_equal Date.new(2024, 6, 1), line.period_start_date
    assert_equal Date.new(2024, 6, 30), line.period_end_date
  end

  def test_writes_minimal_line_item
    invoice = minimal_invoice
    invoice.line_items << LineItem.new(id: "1", invoiced_quantity: "1", unit_code: "C62", line_extension_amount: "10")
    line = write(invoice).at_xpath(LINE, CII_NS)

    assert_equal %w[
      AssociatedDocumentLineDocument SpecifiedLineTradeAgreement
      SpecifiedLineTradeDelivery SpecifiedLineTradeSettlement
    ], child_names(line)
    assert_empty line.at_xpath("ram:SpecifiedLineTradeAgreement", CII_NS).element_children
    assert_equal %w[SpecifiedTradeSettlementLineMonetarySummation],
      child_names(line.at_xpath("ram:SpecifiedLineTradeSettlement", CII_NS))
  end

  def test_strips_trailing_zeros_from_decimals
    invoice = minimal_invoice
    invoice.line_items << LineItem.new(
      id: "1", invoiced_quantity: "1.500", unit_code: "KGM", line_extension_amount: "100.10"
    )
    line = write(invoice).at_xpath(LINE, CII_NS)

    assert_equal "1.5", text(line, "ram:SpecifiedLineTradeDelivery/ram:BilledQuantity")
    assert_equal "100.1", text(line, "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount")
  end

  private

  def write(document)
    parse_xml(Zugpferd::CII::Writer.new.write(document))
  end

  def written_account(account_id)
    invoice = full_invoice
    invoice.payment_instructions.credit_transfers.first.account_id = account_id
    invoice.payment_instructions.credit_transfers.first.account_name = "Seller Clearing"
    write(invoice).at_xpath("//ram:PayeePartyCreditorFinancialAccount", CII_NS)
  end

  def text(node, xpath)
    node.at_xpath(xpath, CII_NS)&.text
  end

  def test_writes_additional_documents_in_xsd_order_and_roundtrips
    invoice = minimal_invoice
    invoice.contract_reference = "C-1"
    invoice.project_reference = "PROJ-1"
    invoice.additional_documents << AdditionalDocument.new(
      id: "DOC-001",
      description: "Timesheet",
      content: "%PDF-1.4\nbinary\x00data".b,
      mime_code: "application/pdf",
      filename: "timesheet.pdf"
    )
    invoice.additional_documents << AdditionalDocument.new(
      id: "DOC-002",
      external_uri: "https://example.com/spec.pdf"
    )

    xml = Zugpferd::CII::Writer.new.write(invoice)
    doc = parse_xml(xml)
    agreement = doc.at_xpath("//ram:ApplicableHeaderTradeAgreement", CII_NS)
    names = child_names(agreement)

    assert_operator names.index("ContractReferencedDocument"), :<, names.index("AdditionalReferencedDocument")
    assert_operator names.rindex("AdditionalReferencedDocument"), :<, names.index("SpecifiedProcuringProject")

    refs = agreement.xpath("ram:AdditionalReferencedDocument", CII_NS)
    assert_equal 2, refs.size
    assert_equal %w[IssuerAssignedID TypeCode Name AttachmentBinaryObject], child_names(refs[0])
    assert_equal %w[IssuerAssignedID URIID TypeCode], child_names(refs[1])
    assert_equal "916", refs[0].at_xpath("ram:TypeCode", CII_NS).text

    read = Zugpferd::CII::Reader.new.read(xml)
    assert_equal 2, read.additional_documents.size
    assert_equal "DOC-001", read.additional_documents[0].id
    assert_equal "Timesheet", read.additional_documents[0].description
    assert_equal "%PDF-1.4\nbinary\x00data".b, read.additional_documents[0].content
    assert_equal "application/pdf", read.additional_documents[0].mime_code
    assert_equal "timesheet.pdf", read.additional_documents[0].filename
    assert_equal "DOC-002", read.additional_documents[1].id
    assert_equal "https://example.com/spec.pdf", read.additional_documents[1].external_uri
    assert_nil read.additional_documents[1].content
  end

  def child_names(node)
    node.element_children.map(&:name)
  end

  def minimal_invoice
    Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
  end

  def deliver_to_address
    DeliverToAddress.new(street_name: "Lagerstr. 1", city_name: "Wien", postal_zone: "1100", country_code: "AT")
  end

  def full_invoice
    invoice = minimal_invoice
    invoice.buyer_reference = "04011000-12345-34"
    invoice.delivery = Delivery.new(actual_delivery_date: Date.new(2024, 6, 10))
    invoice.due_date = Date.new(2024, 6, 29)
    invoice.seller = Seller.new(
      name: "Seller GmbH", legal_form: "GmbH",
      identifiers: [Identifier.new(value: "S-1"), Identifier.new(value: "4000001123452", scheme: "0088")],
      legal_registration_id: Identifier.new(value: "HRB 1234"), trading_name: "Seller", vat_identifier: "DE123456789",
      electronic_address: Identifier.new(value: "seller@example.com", scheme: "EM"),
      contact: SellerContact.new(name: "Max Muster", telephone: "+49 30 123", email: "max@example.com"),
      postal_address: SellerAddress.new(
        street_name: "Hauptstr. 1", city_name: "Berlin", postal_zone: "10115", country_code: "DE"
      )
    )
    invoice.buyer = Buyer.new(name: "Buyer AG")
    invoice.payment_instructions = PaymentInstructions.new(
      payment_means_code: "58", payment_id: "RE-1",
      credit_transfers: [CreditTransfer.new(account_id: "DE89370400440532013000")],
      payment_card: PaymentCard.new(account_id: "1234", holder_name: "Max Muster"),
      direct_debit: DirectDebit.new(mandate_reference: "MANDATE-1", creditor_reference_id: "DE98ZZZ09999999999",
        debited_account_id: "DE02100100109307118603")
    )
    invoice.payment_terms = "Zahlbar in 14 Tagen"
    invoice.tax_breakdown = TaxBreakdown.new(tax_amount: "19.00", currency_code: "EUR")
    invoice.tax_breakdown.subtotals << TaxSubtotal.new(
      taxable_amount: "100.00", tax_amount: "19.00", category_code: "S", currency_code: "EUR",
      percent: BigDecimal(19)
    )
    invoice.allowance_charges << AllowanceCharge.new(
      charge_indicator: false, amount: "5.00", base_amount: BigDecimal(100),
      multiplier_factor: BigDecimal(5), reason_code: "95", reason: "Rabatt",
      tax_category_code: "S", tax_percent: BigDecimal(19)
    )
    invoice.allowance_charges << AllowanceCharge.new(charge_indicator: true, amount: "5.00")
    invoice.line_items << LineItem.new(
      id: "1", invoiced_quantity: "2", unit_code: "H87", line_extension_amount: "100.00",
      note: "Line note",
      item: Item.new(name: "Widget", description: "Blue widget", sellers_identifier: "ART-1",
        tax_category: "S", tax_percent: BigDecimal(19)),
      price: Price.new(amount: "50.00")
    )
    invoice.monetary_totals = MonetaryTotals.new(
      line_extension_amount: "100.00", tax_exclusive_amount: "100.00",
      tax_inclusive_amount: "119.00", payable_amount: "109.00",
      charge_total_amount: BigDecimal(5), allowance_total_amount: BigDecimal(5),
      prepaid_amount: BigDecimal(10)
    )
    invoice
  end
end
