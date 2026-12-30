require "test_helper"

# A rule whose level depends on the specification identifier (BT-24) is
# decided by the document: fatal raises BusinessRuleError where it is
# created, a warning or information is in #warnings. The levels are KoSIT's
# for the XRechnung identifiers, see Zugpferd::Specification.
class OutgoingSpecificationFindingsTest < Minitest::Test
  include OutgoingSample

  Outgoing = Zugpferd::Outgoing
  BillingDocument = Outgoing::BillingDocument
  STANDARD = VatCategory.standard(19)

  # BR-CL-23 is fatal in CEN, a warning in an XRechnung
  def test_a_unit_code_outside_the_list_is_fatal_in_en16931_and_a_warning_in_xrechnung
    stk = ->(identifier) { document(identifier) { |invoice| invoice.line(**line("1"), unit_code: "Stk") } }

    error = assert_raises(Zugpferd::BusinessRuleError) { stk.call(BillingDocument::EN16931) }
    assert_equal [["BR-CL-23"], "BT-130", "Stk"], [error.rules, error.business_term, error.value]
    assert_match "line 1: ", error.message

    assert_equal [["BR-CL-23", :warning]], decided(stk.call(BillingDocument::XRECHNUNG_3_0).warnings)
  end

  # The rules of Peppol are fatal for an XRechnung, warnings otherwise
  def test_a_rule_of_peppol_is_fatal_for_xrechnung_and_a_warning_otherwise
    allowance = lambda do |identifier|
      document(identifier) do |invoice|
        invoice.line(**sample_line("1", "100.00"), vat_category: STANDARD)
        invoice.allowance(amount: "11.00", base_amount: "100.00", percentage: 10, reason: "Discount", vat_category: STANDARD)
      end
    end

    [BillingDocument::XRECHNUNG_3_0, BillingDocument::XRECHNUNG_3_0_EXTENSION].each do |identifier|
      assert_equal ["PEPPOL-EN16931-R040"], assert_raises(Zugpferd::BusinessRuleError) { allowance.call(identifier) }.rules
    end
    [BillingDocument::EN16931, BillingDocument::ZUGFERD_BASIC, BillingDocument::PEPPOL_BILLING_3_0, "urn:example:custom"].each do |identifier|
      assert_equal [["PEPPOL-EN16931-R040", :warning]], decided(allowance.call(identifier).warnings), identifier
    end
  end

  # R120 is a warning in XRechnung too
  def test_a_line_net_amount_off_from_quantity_times_price_is_a_warning_everywhere
    [BillingDocument::XRECHNUNG_3_0, BillingDocument::EN16931].each do |identifier|
      off = document(identifier) { |invoice| invoice.line(**line("1"), quantity: 2) }

      assert_equal [["PEPPOL-EN16931-R120", :warning]], decided(off.warnings), identifier
    end
  end

  # PEPPOL-EN16931-R110 and R111 of the document
  def test_a_line_period_outside_the_invoicing_period_is_fatal_for_xrechnung_only
    outside = lambda do |identifier|
      document(identifier) do |invoice|
        invoice.invoicing_period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
        invoice.line(**line("1")) { |line| line.period(start_date: Date.new(2024, 5, 31)) }
      end
    end

    assert_equal ["PEPPOL-EN16931-R110"], assert_raises(Zugpferd::BusinessRuleError) { outside.call(BillingDocument::XRECHNUNG_3_0) }.rules
    assert_equal [["PEPPOL-EN16931-R110", :warning]], decided(outside.call(BillingDocument::ZUGFERD_EXTENDED).warnings)
  end

  # The XRechnung extension takes XR01 to XR03 (BR-DEX-04), which no CEN list has
  def test_the_extension_takes_the_codes_of_its_own_lists
    seller_identifier = lambda do |identifier, scheme|
      document(identifier, seller_identifier: Outgoing::Identifier.new(value: "1", scheme: scheme)) do |invoice|
        invoice.line(**line("1"))
      end
    end

    assert_equal ["BR-CL-10"], assert_raises(Zugpferd::BusinessRuleError) { seller_identifier.call(BillingDocument::XRECHNUNG_3_0, "XR01") }.rules
    assert_equal [["BR-CL-10", :information]], decided(seller_identifier.call(BillingDocument::XRECHNUNG_3_0_EXTENSION, "XR01").warnings)
    assert_equal ["BR-DEX-04"],
      assert_raises(Zugpferd::BusinessRuleError) { seller_identifier.call(BillingDocument::XRECHNUNG_3_0_EXTENSION, "GLN") }.rules
    assert_empty seller_identifier.call(BillingDocument::XRECHNUNG_3_0_EXTENSION, "0088").warnings
  end

  def test_a_document_without_findings_has_no_warnings
    assert_empty document(BillingDocument::XRECHNUNG_3_0) { |invoice| invoice.line(**line("1")) }.warnings
  end

  def test_a_warning_says_its_level_and_rule
    warning = document(BillingDocument::XRECHNUNG_3_0) { |invoice| invoice.line(**line("1"), quantity: 2) }.warnings.first

    assert_match(/\Awarning: BT-131: line 1: .* \(PEPPOL-EN16931-R120\)/, warning.message)
  end

  private

  def line(id)
    {**sample_line(id, "10.00"), vat_category: STANDARD}
  end

  def decided(findings)
    findings.map { |finding| [finding.rule, finding.level] }
  end

  # The sample with +identifier+ as BT-24; +seller_identifier+ adds a
  # seller identifier (BT-29)
  def document(identifier, seller_identifier: nil, &block)
    outgoing_document(specification_identifier: identifier) do |invoice|
      if seller_identifier
        invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789", identifiers: [seller_identifier]) do |seller|
          seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
        end
      end
      block.call(invoice)
    end
  end
end
