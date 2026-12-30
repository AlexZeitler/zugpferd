require_relative "outgoing_sample"

# Outgoing documents that together use every term Outgoing holds, each
# valid against the XSD and the Schematron of EN 16931 and XRechnung, as
# UBL and CII.
module OutgoingDocuments
  include OutgoingSample

  # @return [Hash{String => Zugpferd::Outgoing::BillingDocument}] by name
  def outgoing_documents
    @outgoing_documents ||= begin
      documents = {}
      {
        "S" => VatCategory.standard(19), "Z" => VatCategory.zero_rated,
        "E" => VatCategory.exempt(reason_code: "VATEX-EU-132"), "AE" => VatCategory.reverse_charge(reason: "Reverse charge"),
        "K" => VatCategory.intra_community(reason_code: "VATEX-EU-IC"), "G" => VatCategory.export(reason_code: "VATEX-EU-G"),
        "L" => VatCategory.canary_islands(7), "M" => VatCategory.ceuta_and_melilla(4)
      }.each do |code, category|
        documents["category #{code}"] = outgoing_document do |invoice|
          # AE and K need the buyer's VAT identifier (BR-AE-02, BR-IC-02), K its delivery (BR-IC-11, BR-IC-12)
          if %w[AE K].include?(code)
            invoice.buyer(name: "Buyer AG", vat_identifier: "ATU12345678") do |buyer|
              buyer.electronic_address(value: "buyer@example.com", scheme: "EM")
              buyer.postal_address(country_code: "AT", city_name: "Wien", postal_zone: "1010")
            end
          end
          if code == "K"
            invoice.delivery_date = Date.new(2024, 6, 10)
            invoice.deliver_to_address(country_code: "AT", city_name: "Wien", postal_zone: "1010")
          end
          invoice.line(**sample_line("1", "100.00"), vat_category: category)
        end
      end
      documents["category O"] = outgoing_document(seller_vat_identifier: nil) do |invoice|
        invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.not_subject(reason: "Not subject to VAT"))
      end
      documents["full invoice"] = full_document("380")
      documents["full credit note"] = full_document("381")
      documents["card payment"] = outgoing_document do |invoice|
        invoice.payment_instructions(payment_means_code: "48", card_account_id: "1234",
          card_holder_name: "Max", card_network_id: "VISA")
        invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.standard(19))
      end
      documents["credit transfer with name and BIC"] = outgoing_document do |invoice|
        invoice.payment_instructions(payment_means_code: "30", account_id: "12345678", account_name: "Seller GmbH",
          payment_service_provider_id: "DEUTDEFF")
        invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.standard(19))
      end
      documents["parties with every identification"] = parties_document
      documents["vat amount given"] = outgoing_document do |invoice|
        standard = VatCategory.standard(19)
        invoice.line(**sample_line("1", "100.00"), vat_category: standard)
        invoice.vat_amount(standard, "19.01")
      end
      documents
    end
  end

  private

  def full_document(type_code)
    outgoing_document(type_code: type_code, tax_currency_code: "CHF", tax_amount_in_tax_currency: "20.10",
      purchase_order_reference: "PO-1", seller_order_reference: "SO-1", contract_reference: "C-1",
      project_reference: "P-1", buyer_accounting_reference: "ACC-1", payment_terms: "14 days",
      prepaid_amount: "10.00", rounding_amount: "0.01", delivery_date: Date.new(2024, 6, 10)) do |invoice|
      standard = VatCategory.standard(19)
      invoice.note(content: "Thanks", subject_code: "AAI")
      invoice.note(content: "Second note")
      invoice.invoicing_period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      invoice.deliver_to_address(country_code: "AT", city_name: "Wien", postal_zone: "1010", street_name: "Ring 1",
        additional_street_name: "Stiege 2", address_line_3: "Top 3", country_subdivision: "W")
      invoice.preceding_invoice(number: "RE-0", issue_date: Date.new(2024, 5, 1))
      invoice.additional_document(id: "TS-1", description: "Timesheet", content: "abc", mime_code: "application/pdf",
        filename: "ts.pdf")
      invoice.additional_document(id: "URL-1", external_uri: "https://example.com/doc")
      invoice.payment_instructions(payment_means_code: "59", payment_id: "REF-1", mandate_reference: "M-1",
        creditor_reference_id: "DE98ZZZ09999999999", debited_account_id: "DE02100100109307118603")
      invoice.line(**sample_line("1", "90.00"), vat_category: standard, quantity: 10, net_price: "10.00",
        note: "Line note", price_base_quantity: 1, item_description: "Desc", sellers_item_identifier: "SKU-1",
        object_identifier: "OBJ-1", object_identifier_scheme: "AAA") do |line|
        line.allowance(amount: "10.00", base_amount: "100.00", percentage: 10, reason: "Discount", reason_code: "95")
        line.period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 15))
      end
      invoice.line(**sample_line("2", "15.00"), vat_category: standard) do |line|
        line.charge(amount: "5.00", reason: "Packing", reason_code: "PC")
        line.net_amount = "20.00"
      end
      invoice.allowance(amount: "1.00", base_amount: "10.00", percentage: 10, reason: "Discount", reason_code: "95",
        vat_category: standard)
      invoice.charge(amount: "4.99", reason: "Freight", reason_code: "FC", vat_category: standard)
    end
  end

  def parties_document
    outgoing_document do |invoice|
      invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789", legal_registration_id: "HRB 12345",
        trading_name: "Seller", tax_registration_identifier: "201/113/40209", legal_form: "GmbH") do |seller|
        seller.identifier(value: "4000001123452", scheme: "0088")
        seller.identifier(value: "LOCAL-1")
        seller.electronic_address(value: "seller@example.com", scheme: "EM")
        seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
        seller.contact(name: "Contact", telephone: "+49 123456", email: "seller@example.com")
      end
      invoice.buyer(name: "Buyer AG", vat_identifier: "ATU12345678", legal_registration_id: "FN 1a", trading_name: "Buyer") do |buyer|
        buyer.identifier(value: "4000001987658", scheme: "0088")
        buyer.electronic_address(value: "buyer@example.com", scheme: "EM")
        buyer.postal_address(country_code: "AT", city_name: "Wien", postal_zone: "1010")
        buyer.contact(name: "B", telephone: "1", email: "b@example.com")
      end
      invoice.line(**sample_line("1", "100.00"), vat_category: VatCategory.standard(19))
    end
  end
end
