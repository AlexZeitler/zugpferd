require "test_helper"

# Decisions 1, 3 and 4 of #116: an outgoing document is built for a target,
# specification and syntax in one value. BT-24 follows from it, the limits
# of its syntax apply where the document is built, to_xml writes its
# syntax, and build returns the document with its warnings.
class OutgoingTargetTest < Minitest::Test
  include OutgoingSample

  Outgoing = Zugpferd::Outgoing
  Target = Outgoing::Target
  STANDARD = VatCategory.standard(19)

  def test_a_target_names_specification_and_syntax
    target = Target.fetch(:xrechnung_3_0_cii)

    assert_equal [Target::XRECHNUNG_3_0_ID, Zugpferd::SyntaxBinding::CII, Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG],
      [target.specification_identifier, target.syntax, target.pdf_profile]
    assert_same target, Target.fetch(target)
    assert_raises(ArgumentError) { Target.fetch(:zugferd_ubl) }
  end

  # A closed set: no target of one's own, and no changed copy
  def test_the_targets_are_a_closed_set
    assert_raises(NoMethodError) do
      Target.new(name: :mine, specification_identifier: "urn:x", syntax: Zugpferd::SyntaxBinding::UBL, pdf_profile: nil)
    end
    assert_raises(NoMethodError) { Target[name: :mine, specification_identifier: "urn:x", syntax: Zugpferd::SyntaxBinding::UBL, pdf_profile: nil] }
    assert_raises(NoMethodError) { Target::XRECHNUNG_3_0_UBL.with(syntax: Zugpferd::SyntaxBinding::CII) }
    assert_same Target::XRECHNUNG_3_0_CII, Target.fetch(:xrechnung_3_0_cii)
    assert Target::ALL.frozen?
  end

  # Pattern matching reads a target like any Data value
  def test_a_target_matches_by_its_members
    matched = case Target::ZUGFERD_BASIC
    in {syntax: Zugpferd::SyntaxBinding::CII, pdf_profile: Zugpferd::PDF::Profile => profile} then profile
    end

    assert_equal Zugpferd::PDF::Profile::ZUGFERD_2_1_BASIC, matched
  end

  # ZUGFeRD exists in CII only, so there is no ZUGFeRD target in UBL
  def test_zugferd_targets_are_cii
    zugferd = Target::ALL.values.select { |target| target.name.start_with?("zugferd") }

    refute_empty zugferd
    assert zugferd.all? { |target| target.syntax.equal?(Zugpferd::SyntaxBinding::CII) && target.pdf? }
  end

  def test_bt24_follows_from_the_target
    document = document_for(:zugferd_basic)

    assert_equal Target::ZUGFERD_BASIC_ID, document.customization_id
    assert_includes document.to_xml, "<ram:ID>#{Target::ZUGFERD_BASIC_ID}</ram:ID>"
  end

  def test_to_xml_writes_the_syntax_of_the_target
    assert_match(/<Invoice /, document_for(:xrechnung_3_0_ubl).to_xml)
    assert_match(/<rsm:CrossIndustryInvoice /, document_for(:xrechnung_3_0_cii).to_xml)
  end

  def test_a_document_has_a_target
    error = assert_raises(ArgumentError) do
      Outgoing::BillingDocument.build(number: "RE-1", issue_date: Date.new(2024, 6, 15)) do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
      end
    end
    assert_match "target", error.message
  end

  # Decision 3: the document and its warnings as a pair
  def test_build_returns_the_document_and_its_warnings
    built = Outgoing::BillingDocument.build(**header) { |invoice| complete(invoice) }
    document, warnings = Outgoing::BillingDocument.build(**header) { |invoice| complete(invoice) }

    assert_instance_of Outgoing::Built, built
    assert_instance_of Outgoing::BillingDocument, document
    assert_equal [], warnings
    assert_equal built.document, document
  end

  # CII has a place for one preceding invoice: the second is refused at
  # the line that gives it, not when the document is written
  def test_a_cii_target_refuses_a_second_preceding_invoice_where_it_is_given
    reached = false
    error = assert_raises(Zugpferd::UnwritableValueError) do
      outgoing_document(target: :xrechnung_3_0_cii) do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: STANDARD)
        invoice.preceding_invoice(number: "RE-0")
        invoice.preceding_invoice(number: "RE-00")
        reached = true
      end
    end

    assert_equal "BG-3", error.business_term
    refute reached
    assert outgoing_document(target: :xrechnung_3_0_ubl) { |invoice| three_preceding_invoices(invoice) }
  end

  # The limits of the syntax also hold for a document from new, and for a copy
  def test_the_limits_of_the_syntax_hold_where_the_document_is_created
    ubl = outgoing_document(target: :xrechnung_3_0_ubl) { |invoice| three_preceding_invoices(invoice) }

    error = assert_raises(Zugpferd::UnwritableValueError) { ubl.with(target: :xrechnung_3_0_cii) }
    assert_equal "BG-3", error.business_term
  end

  def test_to_pdf_is_for_a_pdf_target_only
    error = assert_raises(ArgumentError) { document_for(:xrechnung_3_0_ubl).to_pdf("%PDF-") }
    assert_match "xrechnung_3_0_ubl is no PDF", error.message
  end

  private

  def header
    {number: "RE-1", issue_date: Date.new(2024, 6, 15), target: :xrechnung_3_0_ubl}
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
