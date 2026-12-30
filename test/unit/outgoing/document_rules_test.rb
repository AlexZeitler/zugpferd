require "test_helper"

# The rules of an outgoing document that need several of its values
# (Outgoing::DocumentRules), and those of the payee and the seller tax
# representative. Each case names the rule of EN 16931 or of XRechnung it
# keeps, as the Schematron of UBL and CII test it.
class OutgoingDocumentRulesTest < Minitest::Test
  include OutgoingSample

  Outgoing = Zugpferd::Outgoing
  STANDARD = VatCategory.standard(19)
  EXEMPT = VatCategory.exempt(reason_code: "VATEX-EU-132")
  REVERSE_CHARGE = VatCategory.reverse_charge(reason_code: "VATEX-EU-AE")
  INTRA_COMMUNITY = VatCategory.intra_community(reason_code: "VATEX-EU-IC")
  EXPORT = VatCategory.export(reason_code: "VATEX-EU-G")
  NOT_SUBJECT = VatCategory.not_subject(reason_code: "VATEX-EU-O")

  # x-02 to x-04: the identifiers each VAT category requires of the seller
  # and the buyer
  def test_s_needs_the_seller_vat_or_tax_registration_identifier
    error = assert_rule_broken { document_with(STANDARD, seller_vat_identifier: nil) }
    assert_equal ["BR-S-02"], error.rules
    assert_equal "BT-31/BT-32/BT-63", error.business_term

    assert document_with(STANDARD, seller_vat_identifier: nil, seller: {tax_registration_identifier: "201/113/40209"})
  end

  def test_the_vat_identifier_of_the_seller_tax_representative_stands_in_for_the_seller
    assert document_with(STANDARD, seller_vat_identifier: nil) { |invoice| with_tax_representative(invoice) }
    assert document_with(EXPORT, seller_vat_identifier: nil) { |invoice| with_tax_representative(invoice) }
  end

  def test_names_the_rule_of_where_the_category_is_given
    error = assert_rule_broken do
      document_with(STANDARD, seller_vat_identifier: nil) do |invoice|
        invoice.charge(amount: "5.00", vat_category: STANDARD, reason: "Freight")
      end
    end

    assert_equal %w[BR-S-02 BR-S-04], error.rules
  end

  def test_ae_needs_the_buyer_vat_or_legal_registration_identifier
    error = assert_rule_broken { document_with(REVERSE_CHARGE) }
    assert_equal ["BR-AE-02"], error.rules
    assert_equal "BT-48/BT-47", error.business_term

    assert document_with(REVERSE_CHARGE, buyer: {vat_identifier: "ATU12345678"})
    assert document_with(REVERSE_CHARGE, buyer: {legal_registration_id: Outgoing::Identifier.new(value: "FN 123456a")})
  end

  # K and G count the VAT identifier only, not the tax registration identifier
  def test_k_needs_the_vat_identifiers_of_seller_and_buyer
    error = assert_rule_broken do
      document_with(INTRA_COMMUNITY, seller_vat_identifier: nil, seller: {tax_registration_identifier: "201/113/40209"},
        buyer: {vat_identifier: "ATU12345678"}) { |invoice| with_delivery(invoice) }
    end
    assert_equal ["BR-IC-02"], error.rules
    assert_equal "BT-31/BT-63", error.business_term

    error = assert_rule_broken { document_with(INTRA_COMMUNITY) { |invoice| with_delivery(invoice) } }
    assert_equal "BT-48", error.business_term
  end

  def test_g_needs_the_seller_vat_identifier
    error = assert_rule_broken do
      document_with(EXPORT, seller_vat_identifier: nil, seller: {tax_registration_identifier: "201/113/40209"})
    end

    assert_equal ["BR-G-02"], error.rules
  end

  def test_e_needs_the_seller_vat_or_tax_registration_identifier
    assert_equal ["BR-E-02"], assert_rule_broken { document_with(EXEMPT, seller_vat_identifier: nil) }.rules
  end

  def test_o_allows_no_vat_identifier_of_seller_tax_representative_or_buyer
    assert_equal ["BR-O-02"], assert_rule_broken { document_with(NOT_SUBJECT) }.rules
    assert_equal ["BR-O-02"], assert_rule_broken {
      document_with(NOT_SUBJECT, seller_vat_identifier: nil) { |invoice| with_tax_representative(invoice) }
    }.rules
    assert_equal ["BR-O-02"], assert_rule_broken {
      document_with(NOT_SUBJECT, seller_vat_identifier: nil, buyer: {vat_identifier: "DE987654321"})
    }.rules

    assert document_with(NOT_SUBJECT, seller_vat_identifier: nil)
  end

  # BR-O-11 to BR-O-14
  def test_o_stands_alone
    error = assert_rule_broken do
      document_with(NOT_SUBJECT, seller_vat_identifier: nil) do |invoice|
        invoice.line(**sample_line("2", "10.00"), vat_category: EXEMPT)
        invoice.allowance(amount: "1.00", vat_category: EXEMPT, reason: "Discount")
      end
    end

    assert_equal %w[BR-O-11 BR-O-12 BR-O-13], error.rules
  end

  # BR-IC-11 and BR-IC-12
  def test_k_needs_the_delivery_date_or_invoicing_period_and_the_deliver_to_address
    k = {buyer: {vat_identifier: "ATU12345678"}}
    assert_equal ["BR-IC-11"], assert_rule_broken { document_with(INTRA_COMMUNITY, **k) }.rules
    assert_equal ["BR-IC-12"], assert_rule_broken {
      document_with(INTRA_COMMUNITY, **k) { |invoice| invoice.delivery_date = Date.new(2024, 6, 10) }
    }.rules

    assert document_with(INTRA_COMMUNITY, **k) { |invoice| with_delivery(invoice) }
    with_period = document_with(INTRA_COMMUNITY, **k) do |invoice|
      invoice.invoicing_period(start_date: Date.new(2024, 6, 1))
      invoice.deliver_to_address(country_code: "AT")
    end
    assert with_period
  end

  # BR-CO-25
  def test_an_amount_due_above_zero_needs_a_due_date_or_payment_terms
    error = assert_rule_broken { document_with(STANDARD, due_date: nil) }
    assert_equal ["BR-CO-25"], error.rules

    assert document_with(STANDARD, due_date: nil, payment_terms: "14 days net")
    assert document_with(STANDARD, due_date: nil, prepaid_amount: "11.90")
  end

  # BR-53, PEPPOL-EN16931-R005 and R055
  def test_the_vat_accounting_currency_comes_with_the_vat_total_in_it
    assert_equal ["BR-53"], assert_rule_broken { document_with(STANDARD, tax_currency_code: "CHF") }.rules
    assert_equal [], assert_rule_broken { document_with(STANDARD, tax_amount_in_tax_currency: "1.80") }.rules
    assert_equal ["PEPPOL-EN16931-R005"],
      assert_rule_broken { document_with(STANDARD, tax_currency_code: "EUR", tax_amount_in_tax_currency: "1.90") }.rules
    assert_equal ["PEPPOL-EN16931-R055"],
      assert_rule_broken { document_with(STANDARD, tax_currency_code: "CHF", tax_amount_in_tax_currency: "-1.80") }.rules

    assert document_with(STANDARD, tax_currency_code: "CHF", tax_amount_in_tax_currency: "1.80")
  end

  # PEPPOL-EN16931-R110 and R111
  def test_a_line_period_lies_inside_the_invoicing_period
    june = {start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30)}
    {
      "PEPPOL-EN16931-R110" => {start_date: Date.new(2024, 5, 31)},
      "PEPPOL-EN16931-R111" => {end_date: Date.new(2024, 7, 1)}
    }.each do |rule, line_period|
      error = assert_rule_broken { document_with_line_period(june, line_period) }
      assert_equal [rule], error.rules
    end

    assert document_with_line_period(june, {start_date: Date.new(2024, 6, 10), end_date: Date.new(2024, 6, 20)})
    assert document_with_line_period({start_date: Date.new(2024, 6, 1)}, {end_date: Date.new(2024, 7, 10)})
  end

  # BR-01 to BR-05
  def test_the_document_has_its_mandatory_values
    {
      "BR-01" => {specification_identifier: nil}, "BR-02" => {number: " "}, "BR-03" => {issue_date: nil},
      "BR-04" => {type_code: ""}, "BR-05" => {currency_code: nil}
    }.each do |rule, attributes|
      assert_equal [rule], assert_rule_broken { document_with(STANDARD, **attributes) }.rules
    end
  end

  # BR-01: without a default, a forgotten specification identifier fails
  # where the document is built
  def test_the_specification_identifier_has_no_default
    error = assert_rule_broken { Outgoing::BillingDocument.build(number: "RE-1", issue_date: Date.new(2024, 6, 15)) }

    assert_equal [["BR-01"], "BT-24"], [error.rules, error.business_term]
  end

  # The XRechnung identifiers as the vendored XRechnung Schematron builds
  # them from its versions (common.sch)
  def test_the_xrechnung_identifiers_are_those_of_the_schematron
    common = File.read(File.join(SCHEMAS_PATH, "schematron/xrechnung/schematron/common.sch"))
    version = ->(name) { common[/name="#{name}" value="'([^']+)'"/, 1] }
    cius = "urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_#{version.call("XR-MAJOR-MINOR-VERSION")}"

    assert_equal cius, Outgoing::BillingDocument::XRECHNUNG_3_0
    assert_equal "#{cius}#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_#{version.call("XR-MAJOR-MINOR-VERSION")}",
      Outgoing::BillingDocument::XRECHNUNG_3_0_EXTENSION
  end

  # BR-17: a payee has a name and is not the seller
  def test_the_payee_has_a_name_and_differs_from_the_seller
    assert_equal ["BR-17"], assert_rule_broken { Outgoing::Payee.new(name: " ") }.rules
    assert_equal ["BR-17"], assert_rule_broken { document_with(STANDARD) { |invoice| invoice.payee(name: "Seller GmbH") } }.rules
    assert_equal ["BR-17"], assert_rule_broken {
      document_with(STANDARD) { |invoice| invoice.payee(name: "Factoring AG", legal_registration_id: Outgoing::Identifier.new(value: "HRB 12345")) }
    }.rules

    document = document_with(STANDARD) { |invoice| invoice.payee(name: "Factoring AG") }
    assert_equal "Factoring AG", document.to_billing_document.payee.name
  end

  # BR-17 compares the legal registration identifiers by value, as the CII
  # Schematron does: a scheme on one side only makes no other party
  def test_the_payee_rule_compares_the_legal_registration_identifiers_by_value
    assert_equal ["BR-17"], assert_rule_broken {
      document_with(STANDARD) do |invoice|
        invoice.payee(name: "Factoring AG", legal_registration_id: Outgoing::Identifier.new(value: "HRB 12345", scheme: "0204"))
      end
    }.rules

    document = document_with(STANDARD) do |invoice|
      invoice.payee(name: "Factoring AG", legal_registration_id: Outgoing::Identifier.new(value: "HRB 99999"))
    end
    assert_equal "HRB 99999", document.to_billing_document.payee.legal_registration_id.value
  end

  # BR-18, BR-19, BR-20 and BR-56
  def test_the_seller_tax_representative_has_a_name_vat_identifier_and_address_with_a_country
    address = Outgoing::SellerTaxRepresentativeAddress.new(country_code: "DE")
    {
      "BR-18" => {name: nil, vat_identifier: "DE1", postal_address: address},
      "BR-56" => {name: "Tax Rep", vat_identifier: "", postal_address: address},
      "BR-19" => {name: "Tax Rep", vat_identifier: "DE1", postal_address: nil}
    }.each do |rule, attributes|
      assert_equal [rule], assert_rule_broken { Outgoing::SellerTaxRepresentative.new(**attributes) }.rules
    end
    assert_equal ["BR-20"], assert_rule_broken { Outgoing::SellerTaxRepresentativeAddress.new(country_code: " ") }.rules
  end

  private

  def assert_rule_broken(&block)
    assert_raises(Zugpferd::BusinessRuleError, &block)
  end

  # The sample with one line of +vat_category+; +seller+ and +buyer+ add
  # attributes to the parties of the sample
  def document_with(vat_category, seller_vat_identifier: "DE123456789", seller: {}, buyer: {}, **attributes)
    outgoing_document(seller_vat_identifier: seller_vat_identifier, **attributes) do |invoice|
      seller_attributes = {name: "Seller GmbH", vat_identifier: seller_vat_identifier,
                           legal_registration_id: Outgoing::Identifier.new(value: "HRB 12345")}
      invoice.seller(**seller_attributes, **seller) { |party| party.postal_address(country_code: "DE") }
      invoice.buyer(name: "Buyer AG", **buyer) { |party| party.postal_address(country_code: "AT") }
      invoice.line(**sample_line("1", "10.00"), vat_category: vat_category)
      yield invoice if block_given?
    end
  end

  def document_with_line_period(invoicing_period, line_period)
    document_with(STANDARD) do |invoice|
      invoice.invoicing_period(**invoicing_period)
      invoice.line(**sample_line("2", "10.00"), vat_category: STANDARD) { |line| line.period(**line_period) }
    end
  end

  def with_tax_representative(invoice)
    invoice.seller_tax_representative(name: "Tax Rep GmbH", vat_identifier: "DE987654321",
      postal_address: {country_code: "DE"})
  end

  def with_delivery(invoice)
    invoice.delivery_date = Date.new(2024, 6, 10)
    invoice.deliver_to_address(country_code: "AT")
  end
end
