require "test_helper"

# The level of a rule by the specification identifier (BT-24), generated
# from KoSIT's validator configuration and the XRechnung Schematron.
class SpecificationTest < Minitest::Test
  Specification = Zugpferd::Specification
  BillingDocument = Zugpferd::Outgoing::BillingDocument

  def test_generated_file_matches_the_validator_configuration_and_the_schematron
    load File.expand_path("../../bin/generate-specifications", __dir__)
    sources = [SpecificationGenerator::SCENARIOS, SpecificationGenerator::COMMON, *SpecificationGenerator::XRECHNUNG.values]
    skip "run bin/setup-schemas" unless sources.all? { |source| File.exist?(File.join(SCHEMAS_PATH, source)) }

    assert_equal SpecificationGenerator.file(SCHEMAS_PATH),
      File.read(File.expand_path("../../#{SpecificationGenerator::PATH}", __dir__)),
      "#{SpecificationGenerator::PATH} is out of date, run bin/generate-specifications"
  end

  # The constants of Outgoing name what KoSIT validates
  def test_knows_the_xrechnung_identifiers_of_outgoing
    [BillingDocument::XRECHNUNG_3_0, BillingDocument::XRECHNUNG_3_0_EXTENSION].each do |identifier|
      assert Zugpferd::Specifications::XRECHNUNG.key?(identifier), identifier
    end
  end

  def test_levels
    assert_equal :warning, Specification.level(BillingDocument::XRECHNUNG_3_0, "BR-CL-23")
    assert_equal :fatal, Specification.level(BillingDocument::EN16931, "BR-CL-23")
    assert_equal :fatal, Specification.level(BillingDocument::XRECHNUNG_3_0, "PEPPOL-EN16931-R040")
    assert_equal :warning, Specification.level(BillingDocument::XRECHNUNG_3_0, "PEPPOL-EN16931-R120")
    assert_equal :warning, Specification.level(BillingDocument::ZUGFERD_BASIC, "PEPPOL-EN16931-R040")
    assert_equal :fatal, Specification.level(nil, "BR-CL-17")
  end

  def test_code_findings
    both = %w[UBL CII]

    assert_nil Specification.code_finding(BillingDocument::EN16931, "C62", "BR-CL-23", both)
    assert_equal ["BR-CL-23", :fatal], Specification.code_finding(BillingDocument::EN16931, "Stk", "BR-CL-23", both)
    assert_equal ["BR-CL-23", :warning], Specification.code_finding(BillingDocument::XRECHNUNG_3_0, "Stk", "BR-CL-23", both)
    assert_equal ["BR-CL-10", :fatal], Specification.code_finding(BillingDocument::XRECHNUNG_3_0, "XR01", "BR-CL-10", both)
    assert_equal ["BR-CL-10", :information],
      Specification.code_finding(BillingDocument::XRECHNUNG_3_0_EXTENSION, "XR01", "BR-CL-10", both)
    assert_equal ["BR-DEX-04", :fatal],
      Specification.code_finding(BillingDocument::XRECHNUNG_3_0_EXTENSION, "GLN", "BR-CL-10", both)
  end
end
