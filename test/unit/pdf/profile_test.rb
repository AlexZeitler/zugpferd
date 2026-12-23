require "test_helper"
require "zugpferd/pdf"

class ProfileTest < Minitest::Test
  Profile = Zugpferd::PDF::Profile

  # The Version property as Mustangproject writes it; zugferd.ps writes 1p2
  # for XRECHNUNG.
  def test_version_value
    {
      ["2p1", "EN 16931"] => "1.0",
      ["2p1", "XRECHNUNG"] => "1.0",
      ["2p0", "BASIC"] => "2p0",
      ["2p0", "XRECHNUNG"] => "2p0",
      ["1p0", "COMFORT"] => "1.0",
      ["rc", "anything"] => "RC",
    }.each do |(version, level), value|
      assert_equal value, Profile.new(version: version, conformance_level: level).version_value, "#{version} #{level}"
    end
  end

  # Per version and conformance level: file name, namespace URI, prefix.
  def test_names_and_namespaces
    {
      ["2p1", "EN 16931"] => ["factur-x.xml", "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#", "fx"],
      ["2p1", "XRECHNUNG"] => ["xrechnung.xml", "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#", "fx"],
      ["2p0", "BASIC"] => ["zugferd-invoice.xml", "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#", "zf"],
      ["2p0", "XRECHNUNG"] => ["xrechnung.xml", "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#", "zf"],
      ["1p0", "COMFORT"] => ["ZUGFeRD-invoice.xml", "urn:ferd:pdfa:CrossIndustryDocument:invoice:1p0#", "zf"],
      ["rc", "anything"] => ["ZUGFeRD-invoice.xml", "urn:ferd:pdfa:invoice:rc#", "zf"],
    }.each do |(version, level), (file_name, namespace, prefix)|
      profile = Profile.new(version: version, conformance_level: level)

      assert_equal [file_name, namespace, prefix], [profile.file_name, profile.namespace_uri, profile.prefix],
        "#{version} #{level}"
    end
  end

  # As zugferd.ps does, so the embedders write the same XMP.
  def test_writes_basic_for_a_level_rc_and_1p0_do_not_have
    assert_equal "BASIC", Profile.new(version: "rc", conformance_level: "EN 16931").xmp_conformance_level
    assert_equal "COMFORT", Profile.new(version: "rc", conformance_level: "COMFORT").xmp_conformance_level
    assert_equal "EXTENDED", Profile.new(version: "1p0", conformance_level: "EXTENDED").xmp_conformance_level
    assert_equal "XRECHNUNG", Profile.new(version: "2p1", conformance_level: "XRECHNUNG").xmp_conformance_level
  end

  def test_names_the_schema_after_the_family
    assert_equal "Factur-X PDFA Extension Schema", Profile.new(version: "2p1", conformance_level: "BASIC").schema_name
    assert_equal "ZUGFeRD PDFA Extension Schema", Profile.new(version: "2p0", conformance_level: "BASIC").schema_name
  end

  # Factur-X 1.07.2, 6.2.2.
  def test_relates_minimum_and_basic_wl_as_data
    assert_equal :Data, Profile.new(version: "2p1", conformance_level: "MINIMUM").af_relationship
    assert_equal :Data, Profile.new(version: "2p0", conformance_level: "BASIC WL").af_relationship
    assert_equal :Alternative, Profile.new(version: "2p1", conformance_level: "EN 16931").af_relationship
    assert_equal :Alternative, Profile.new(version: "1p0", conformance_level: "BASIC").af_relationship
  end

  def test_rejects_an_unknown_version
    error = assert_raises(ArgumentError) { Profile.new(version: "9p9", conformance_level: "EN 16931") }
    assert_match(/Unknown version: 9p9/, error.message)
  end

  def test_rejects_a_conformance_level_the_version_does_not_have
    error = assert_raises(ArgumentError) { Profile.new(version: "1p0", conformance_level: "EN 16931") }
    assert_match(/Unknown conformance level 'EN 16931' for version 1p0/, error.message)
  end

  def test_is_a_frozen_value
    profile = Profile.new(version: "2p1", conformance_level: "BASIC")

    assert profile.frozen?
    assert_equal profile, Profile.new(version: "2p1", conformance_level: "BASIC")
  end
end
