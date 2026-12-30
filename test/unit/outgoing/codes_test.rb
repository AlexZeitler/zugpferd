require "test_helper"

# Every code an outgoing value takes is checked against its code list of
# EN 16931 (BR-CL), as both the UBL and the CII Schematron take it, and
# every value a rule makes mandatory is required where it is given.
class OutgoingCodesTest < Minitest::Test
  Outgoing = Zugpferd::Outgoing
  STANDARD = Outgoing::VatCategory.standard(19)

  LINE = {id: "1", quantity: 1, unit_code: "C62", net_amount: "10.00", net_price: "10.00", item_name: "Item",
          vat_category: STANDARD}.freeze

  def test_each_code_is_checked_with_its_rule_and_business_term
    {
      ["BR-CL-14", "BT-40"] => -> { Outgoing::SellerAddress.new(country_code: "Germany") },
      ["BR-CL-14", "BT-55"] => -> { Outgoing::BuyerAddress.new(country_code: "XX") },
      ["BR-CL-14", "BT-69"] => -> { Outgoing::SellerTaxRepresentativeAddress.new(country_code: "D") },
      ["BR-CL-14", "BT-80"] => -> { Outgoing::DeliverToAddress.new(country_code: "de") },
      ["BR-CL-16", "BT-81"] => -> { Outgoing::PaymentInstructions.new(payment_means_code: "SEPA") },
      ["BR-CL-22", "BT-121"] => -> { Outgoing::VatCategory.exempt(reason_code: "VATEX-DE-1") },
      ["BR-CL-19", "BT-98"] => -> { Outgoing::AllowanceCharge.new(charge: false, amount: 1, vat_category: STANDARD, reason_code: "FC") },
      ["BR-CL-20", "BT-105"] => -> { Outgoing::AllowanceCharge.new(charge: true, amount: 1, vat_category: STANDARD, reason_code: "95") },
      ["BR-CL-19", "BT-140"] => -> { Outgoing::LineAllowanceCharge.new(charge: false, amount: 1, reason_code: "XX") },
      ["BR-CL-20", "BT-145"] => -> { Outgoing::LineAllowanceCharge.new(charge: true, amount: 1, reason_code: "XX") },
      ["BR-CL-23", "BT-130"] => -> { Outgoing::Line.new(**LINE, unit_code: "Stk") },
      ["BR-CL-07", "BT-128-1"] => -> { Outgoing::Line.new(**LINE, object_identifier: "1", object_identifier_scheme: "XX") },
      ["BR-CL-24", "BT-125-1"] => -> { Outgoing::AdditionalDocument.new(id: "A-1", mime_code: "application/zip") },
      ["BR-CL-08", "BT-21"] => -> { Outgoing::InvoiceNote.new(content: "x", subject_code: "XYZ") },
      ["BR-CL-10", "BT-60-1"] => -> { Outgoing::Payee.new(name: "x", identifier: Outgoing::Identifier.new(value: "1", scheme: "GLN")) },
      ["BR-CL-11", "BT-61-1"] => -> { Outgoing::Payee.new(name: "x", legal_registration_id: Outgoing::Identifier.new(value: "1", scheme: "HRB")) },
      ["BR-CL-11", "BT-30-1"] => -> { seller(legal_registration_id: Outgoing::Identifier.new(value: "1", scheme: "HRB")) },
      ["BR-CL-11", "BT-47-1"] => -> { buyer(legal_registration_id: Outgoing::Identifier.new(value: "1", scheme: "HRB")) },
      ["BR-CL-10", "BT-46-1"] => -> { buyer(identifier: Outgoing::Identifier.new(value: "1", scheme: "GLN")) },
      ["BR-CL-25", "BT-49-1"] => -> { buyer(electronic_address: Outgoing::Identifier.new(value: "x@example.com", scheme: "EMAIL")) },
      ["BR-CL-10", "BT-29-1"] => -> { seller(identifiers: [Outgoing::Identifier.new(value: "1", scheme: "SEPA")]) },
      ["BR-CL-25", "BT-34-1"] => -> { seller(electronic_address: Outgoing::Identifier.new(value: "x@example.com", scheme: "EMAIL")) }
    }.each do |(rule, business_term), attempt|
      if Zugpferd::Specification::DEPENDENT_RULES.include?(rule)
        # Its level depends on BT-24: a finding the document decides
        findings = attempt.call.findings.map { |finding| [finding.rule, finding.business_term] }

        assert_includes findings, [rule, business_term]
      else
        error = assert_raises(Zugpferd::BusinessRuleError, business_term) { attempt.call }

        assert_equal [[rule], business_term], [error.rules, error.business_term]
      end
    end
  end

  # As the Schematron reads it: whitespace around a code does not count,
  # but in a MIME code; case does not count in an exemption reason code
  def test_reads_a_code_as_the_schematron_does
    assert Outgoing::SellerAddress.new(country_code: " DE ")
    assert Outgoing::VatCategory.exempt(reason_code: "vatex-eu-132")
    assert_equal ["BR-CL-24"], Outgoing::AdditionalDocument.new(id: "A-1", mime_code: " application/pdf").findings.map(&:rule)
  end

  # The UBL Schematron has SS in its country list, the CII one AN
  def test_refuses_a_code_that_one_syntax_does_not_take
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::SellerAddress.new(country_code: "SS") }

    assert_match "which the CII Schematron does not take", error.message
  end

  # BR-CO-09: the country prefix of a VAT identifier, EL for Greece
  def test_a_vat_identifier_starts_with_a_country_code
    [-> { seller(vat_identifier: "123456789") }, -> { buyer(vat_identifier: "XY123456789") },
      -> { Outgoing::SellerTaxRepresentative.new(name: "x", vat_identifier: "1", postal_address: Outgoing::SellerTaxRepresentativeAddress.new(country_code: "DE")) }]
      .zip(%w[BT-31 BT-48 BT-63]).each do |attempt, business_term|
        error = assert_raises(Zugpferd::BusinessRuleError) { attempt.call }
        assert_equal [["BR-CO-09"], business_term], [error.rules, error.business_term]
      end

    assert buyer(vat_identifier: "EL123456789")
  end

  # BR-62 and BR-63
  def test_an_electronic_address_has_a_scheme
    error = assert_raises(Zugpferd::BusinessRuleError) { seller(electronic_address: Outgoing::Identifier.new(value: "x@example.com")) }
    assert_equal ["BR-62"], error.rules
    error = assert_raises(Zugpferd::BusinessRuleError) { buyer(electronic_address: Outgoing::Identifier.new(value: "x@example.com")) }
    assert_equal ["BR-63"], error.rules
  end

  # BR-21, BR-23, BR-25, BR-49, BR-52 and BR-55
  def test_each_mandatory_value_is_required
    {
      "BR-21" => -> { Outgoing::Line.new(**LINE, id: " ") },
      "BR-23" => -> { Outgoing::Line.new(**LINE, unit_code: nil) },
      "BR-25" => -> { Outgoing::Line.new(**LINE, item_name: "") },
      "BR-49" => -> { Outgoing::PaymentInstructions.new(payment_means_code: nil) },
      "BR-52" => -> { Outgoing::AdditionalDocument.new(id: nil) },
      "BR-55" => -> { Outgoing::PrecedingInvoice.new(number: "") }
    }.each do |rule, attempt|
      assert_equal [rule], assert_raises(Zugpferd::BusinessRuleError, rule) { attempt.call }.rules
    end
  end

  private

  def seller(**attributes)
    Outgoing::Seller.new(name: "Seller GmbH", vat_identifier: "DE123456789",
      postal_address: Outgoing::SellerAddress.new(country_code: "DE"), **attributes)
  end

  def buyer(**attributes)
    Outgoing::Buyer.new(name: "Buyer AG", postal_address: Outgoing::BuyerAddress.new(country_code: "DE"), **attributes)
  end
end
