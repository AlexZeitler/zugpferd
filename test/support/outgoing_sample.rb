# Builds outgoing documents for the tests with Document.build. The header,
# parties and payment meet XRechnung, so that a test gives only what it is
# about in the block.
module OutgoingSample
  VatCategory = Zugpferd::Builder::VatCategory

  # @param seller_vat_identifier [String, nil] nil for a seller that is not
  #   subject to VAT, as O requires (BR-O-02)
  # @param attributes [Hash] attributes of BillingDocument.build
  # @yieldparam invoice [Zugpferd::Builder::BillingDocumentBuilder] to add
  #   lines, allowances and charges
  # @return [Zugpferd::Builder::BillingDocument] the document of the pair
  #   BillingDocument.build returns
  def outgoing_document(seller_vat_identifier: "DE123456789", **attributes)
    document, _warnings = Zugpferd::Builder.build(
      number: "RE-1", issue_date: Date.new(2024, 6, 15), due_date: Date.new(2024, 7, 15),
      target: Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL, profile_id: "urn:fdc:peppol.eu:2017:poacc:billing:01:1.0",
      buyer_reference: "BUYER-REF", **attributes
    ) do |invoice|
      invoice.seller(name: "Seller GmbH", vat_identifier: seller_vat_identifier, legal_registration_id: "HRB 12345") do |seller|
        seller.electronic_address(value: "seller@example.com", scheme: "EM")
        seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115", street_name: "Teststr. 1")
        seller.contact(name: "Contact", telephone: "+49 123456", email: "seller@example.com")
      end
      invoice.buyer(name: "Buyer AG") do |buyer|
        buyer.electronic_address(value: "buyer@example.com", scheme: "EM")
        buyer.postal_address(country_code: "DE", city_name: "Munich", postal_zone: "80331")
      end
      invoice.payment_instructions(payment_means_code: "58", account_id: "DE89370400440532013000")
      yield invoice if block_given?
    end
    document
  end

  # The attributes of a line of one piece at +net_amount+, for
  # BillingDocumentBuilder#line and Line.new; the VAT category is the test's
  def sample_line(id, net_amount)
    {id: id, quantity: 1, unit_code: "C62", net_amount: net_amount, net_price: net_amount, item_name: "Item #{id}"}
  end
end
