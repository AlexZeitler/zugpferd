require "test_helper"

class SpecificationTest < Minitest::Test
  include ValidatorHelper

  Specification = Zugpferd::Specification

  def test_finds_a_specification_by_bt_24
    assert_equal Specification::XRECHNUNG_3_0, Specification.for(Specification::XRECHNUNG_3_0.identifier)
    assert_equal Specification::EN16931, Specification.for(" urn:cen.eu:en16931:2017\n")
    assert_nil Specification.for("urn:example:unknown")
    assert_nil Specification.for(nil)
  end

  def test_zugferd_exists_in_cii_only
    zugferd = [Specification::ZUGFERD_MINIMUM, Specification::ZUGFERD_BASIC_WL, Specification::ZUGFERD_BASIC,
      Specification::ZUGFERD_EXTENDED]

    assert_equal [[Zugpferd::SyntaxBinding::CII_D16B]], zugferd.map(&:syntaxes).uniq
  end

  def test_the_specifications_are_a_closed_set
    attributes = {name: "Mine", identifier: "urn:x", syntaxes: []}

    assert_raises(NoMethodError) { Specification.new(**attributes) }
    assert_raises(NoMethodError) { Specification[**attributes] }
    assert_raises(NoMethodError) { Specification::EN16931.with(**attributes) }
  end

  # The identifiers of XRechnung as its Schematron states them
  def test_the_xrechnung_identifiers_match_the_schematron
    path = File.join(SCHEMAS_PATH, "schematron/xrechnung/schematron/common.sch")
    skip "run bin/setup-schemas" unless File.exist?(path)

    schematron = File.read(path)
    version = schematron[/name="XR-MAJOR-MINOR-VERSION" value="'([^']+)'"/, 1]
    cius = schematron[/name="XR-CIUS-ID" value="concat\('([^']+)'/, 1] + version
    extension = cius + schematron[/name="XR-EXTENSION-ID" value="concat\(\$XR-CIUS-ID, '([^']+)'/, 1] + version

    assert_equal [cius, extension],
      [Specification::XRECHNUNG_3_0.identifier, Specification::XRECHNUNG_3_0_EXTENSION.identifier]
  end
end
