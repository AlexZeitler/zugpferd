require "test_helper"

# Decisions 1, 3 and 4 of #116: an outgoing document is built for a target,
# specification and syntax in one value. BT-24 follows from it, the limits
# of its syntax apply where the document is built, to_xml writes its
# syntax, and build returns the document with its warnings.
class BuilderTargetTest < Minitest::Test
  include OutgoingSample

  Builder = Zugpferd::Builder
  Target = Builder::Target
  STANDARD = VatCategory.standard(19)

  def test_a_target_names_specification_and_syntax
    target = Target::XRECHNUNG_3_0_CII

    assert_equal [Zugpferd::Specification::XRECHNUNG_3_0, Zugpferd::SyntaxBinding::CII_D16B,
      Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG], [target.specification, target.syntax, target.pdf_profile]
    assert_equal "XRechnung 3.0 in CII D16B", target.to_s
  end

  # A closed set: no target of one's own, no changed copy, no name for one
  def test_the_targets_are_a_closed_set
    attributes = {specification: Zugpferd::Specification::ZUGFERD_BASIC, syntax: Zugpferd::SyntaxBinding::UBL_2_1, pdf_profile: nil}

    assert_raises(NoMethodError) { Target.new(**attributes) }
    assert_raises(NoMethodError) { Target[**attributes] }
    assert_raises(NoMethodError) { Target::ZUGFERD_BASIC.with(syntax: Zugpferd::SyntaxBinding::UBL_2_1) }
    assert_raises(ArgumentError) { document_for(:xrechnung_3_0_ubl) }
    assert Target::ALL.frozen?
  end

  # Pattern matching reads a target like any Data value
  def test_a_target_matches_by_its_members
    matched = case Target::ZUGFERD_BASIC
    in {syntax: Zugpferd::SyntaxBinding::CII_D16B, pdf_profile: Zugpferd::PDF::Profile => profile} then profile
    end

    assert_equal Zugpferd::PDF::Profile::ZUGFERD_2_1_BASIC, matched
  end

  # E.g. no ZUGFeRD in UBL
  def test_each_specification_exists_in_the_syntax_of_its_target
    assert(Target::ALL.all? { |target| target.specification.exists_in?(target.syntax) })
  end

  def test_bt24_follows_from_the_target
    document = document_for(Zugpferd::Builder::Target::ZUGFERD_BASIC)

    assert_equal Zugpferd::Specification::ZUGFERD_BASIC.identifier, document.customization_id
    assert_includes document.to_xml, "<ram:ID>#{Zugpferd::Specification::ZUGFERD_BASIC.identifier}</ram:ID>"
  end

  def test_to_xml_writes_the_syntax_of_the_target
    assert_match(/<Invoice /, document_for(Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL).to_xml)
    assert_match(/<rsm:CrossIndustryInvoice /, document_for(Zugpferd::Builder::Target::XRECHNUNG_3_0_CII).to_xml)
  end

  def test_a_document_has_a_target
    error = assert_raises(ArgumentError) do
      Builder.build(number: "RE-1", issue_date: Date.new(2024, 6, 15)) do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      end
    end
    assert_match "target", error.message
  end

  # Decision 3: the document and its warnings as a pair
  def test_build_returns_the_document_and_its_warnings
    built = Builder.build(**header) { |invoice| complete(invoice) }
    document, warnings = Builder.build(**header) { |invoice| complete(invoice) }

    assert_instance_of Builder::Built, built
    assert_instance_of Builder::BillingDocument, document
    assert_equal [], warnings
    assert_equal built.document, document
  end

  # The same data, a line period that starts before the invoicing period
  # (PEPPOL-EN16931-R110): the validator of an XRechnung rejects it, that of
  # ZUGFeRD does not know the rule
  def test_a_broken_rule_is_fatal_or_a_warning_by_the_target
    [Target::XRECHNUNG_3_0_UBL, Target::XRECHNUNG_3_0_CII].each do |target|
      error = assert_raises(Zugpferd::BusinessRuleError) { build_with_early_line(target) }

      assert_equal [["PEPPOL-EN16931-R110"], "BT-134", "2024-05-31"], [error.rules, error.business_term, error.value]
    end

    [Target::ZUGFERD_EN16931, Target::EN16931_UBL].each do |target|
      document, warnings = build_with_early_line(target)

      assert_equal ["PEPPOL-EN16931-R110"], warnings.flat_map { |warning| warning.rule.ids }
      assert_match "starts on or after the invoicing period, 2024-06-01", warnings.first.message
      assert_includes document.to_xml, target.syntax.ubl? ? "2024-05-31" : "20240531"
    end
  end

  # A unit code outside BR-CL-23: KoSIT reports it for an XRechnung as a
  # warning, the CEN Schematron rejects it
  def test_a_wrong_code_is_fatal_or_a_warning_by_the_target
    [Target::XRECHNUNG_3_0_UBL, Target::XRECHNUNG_3_0_CII, Target::XRECHNUNG_3_0_EXTENSION_UBL].each do |target|
      _document, warnings = build(target) { |invoice| invoice.line(**sample_line("7", "10.00"), unit_code: "Stk", vat_category: STANDARD) }

      assert_equal ['BT-130: line 7: a code of its code list (BR-CL-23), got "Stk"'], warnings.map(&:message)
    end
    [Target::EN16931_UBL, Target::ZUGFERD_BASIC].each do |target|
      error = assert_raises(Zugpferd::BusinessRuleError) do
        build(target) { |invoice| invoice.line(**sample_line("7", "10.00"), unit_code: "Stk", vat_category: STANDARD) }
      end

      assert_equal [["BR-CL-23"], "Stk"], [error.rules, error.value]
    end
  end

  # The extension has a list of its own, asked next to the one of EN 16931
  def test_the_extension_takes_its_own_codes
    with_scheme = lambda do |target, scheme|
      build(target) { |invoice| invoice.buyer(name: "Buyer AG", identifier: Builder::Identifier.new(value: "1", scheme: scheme)) { |buyer| buyer.postal_address(country_code: "DE") } }
    end
    [Target::XRECHNUNG_3_0_EXTENSION_UBL, Target::XRECHNUNG_3_0_EXTENSION_CII].each do |target|
      assert_empty with_scheme.call(target, "XR01").warnings
      assert_equal ["BR-DEX-04"], assert_raises(Zugpferd::BusinessRuleError) { with_scheme.call(target, "GLN") }.rules
    end
    assert_equal ["BR-CL-10"], assert_raises(Zugpferd::BusinessRuleError) { with_scheme.call(Target::XRECHNUNG_3_0_UBL, "XR01") }.rules
  end

  # PEPPOL-EN16931-R120 is a warning, also for an XRechnung
  def test_a_line_net_amount_that_does_not_follow_is_a_warning
    net_amount = lambda do |target, amount, currency|
      build(target, currency_code: currency) { |invoice| invoice.line(**sample_line("7", amount), net_price: "10.00", vat_category: STANDARD) }.warnings
    end
    Target::ALL.each do |target|
      assert_empty net_amount.call(target, "10.02", "EUR")
      assert_equal [["PEPPOL-EN16931-R120"]], net_amount.call(target, "10.03", "EUR").map { |warning| warning.rule.ids }
      assert_empty net_amount.call(target, "10.50", "HUF")
    end
  end

  # CII has a place for one preceding invoice: the second is refused at
  # the line that gives it, not when the document is written
  def test_a_cii_target_refuses_a_second_preceding_invoice_where_it_is_given
    reached = false
    error = assert_raises(Zugpferd::UnwritableValueError) do
      outgoing_document(target: Zugpferd::Builder::Target::XRECHNUNG_3_0_CII) do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
        invoice.preceding_invoice(number: "RE-0")
        invoice.preceding_invoice(number: "RE-00")
        reached = true
      end
    end

    assert_equal "BG-3", error.business_term
    refute reached
    assert outgoing_document(target: Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL) { |invoice| three_preceding_invoices(invoice) }
  end

  # The limits of the syntax also hold for a document from new, and for a copy
  def test_the_limits_of_the_syntax_hold_where_the_document_is_created
    ubl = outgoing_document(target: Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL) { |invoice| three_preceding_invoices(invoice) }

    error = assert_raises(Zugpferd::UnwritableValueError) { ubl.with(target: Zugpferd::Builder::Target::XRECHNUNG_3_0_CII) }
    assert_equal "BG-3", error.business_term
  end

  def test_to_pdf_is_for_a_pdf_target_only
    error = assert_raises(ArgumentError) { document_for(Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL).to_pdf("%PDF-") }
    assert_match "XRechnung 3.0 in UBL 2.1 is no PDF", error.message
  end

  private

  def build(target, **attributes)
    Builder.build(**header, **attributes, target: target) do |invoice|
      complete(invoice)
      yield invoice
    end
  end

  def build_with_early_line(target)
    Builder.build(**header, target: target) do |invoice|
      complete(invoice)
      invoice.invoicing_period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
      invoice.line(**sample_line("2", "10.00"), vat_category: STANDARD) { |line| line.period(start_date: Date.new(2024, 5, 31)) }
    end
  end

  def header
    {number: "RE-1", issue_date: Date.new(2024, 6, 15), target: Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL}
  end

  def complete(invoice)
    invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
      seller.postal_address(country_code: "DE", city_name: "Berlin")
    end
    invoice.buyer(name: "Buyer AG") { |buyer| buyer.postal_address(country_code: "DE") }
    invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
  end

  def document_for(target)
    outgoing_document(target: target) { |invoice| invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD) }
  end

  def three_preceding_invoices(invoice)
    invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
    %w[RE-0 RE-00 RE-000].each { |number| invoice.preceding_invoice(number: number) }
  end
end
