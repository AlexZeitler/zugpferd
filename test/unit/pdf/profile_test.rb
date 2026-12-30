require "test_helper"
require "zugpferd/pdf"

class ProfileTest < Minitest::Test
  Profile = Zugpferd::PDF::Profile

  # The Version property as Mustangproject writes it; zugferd.ps writes 1p2
  # for XRECHNUNG.
  def test_version_value
    {
      Profile::ZUGFERD_2_1_EN16931 => "1.0",
      Profile::ZUGFERD_2_1_XRECHNUNG => "1.0",
      Profile::ZUGFERD_2_0_BASIC => "2p0",
      Profile::ZUGFERD_2_0_XRECHNUNG => "2p0",
      Profile::ZUGFERD_1_0_COMFORT => "1.0",
      Profile::ZUGFERD_RC_BASIC => "RC"
    }.each do |profile, value|
      assert_equal value, profile.version_value, profile.inspect
    end
  end

  # Per profile: file name, namespace URI, prefix.
  def test_names_and_namespaces
    {
      Profile::ZUGFERD_2_1_EN16931 => ["factur-x.xml", "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#", "fx"],
      Profile::ZUGFERD_2_1_XRECHNUNG => ["xrechnung.xml", "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#", "fx"],
      Profile::ZUGFERD_2_0_BASIC => ["zugferd-invoice.xml", "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#", "zf"],
      Profile::ZUGFERD_2_0_XRECHNUNG => ["xrechnung.xml", "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#", "zf"],
      Profile::ZUGFERD_1_0_COMFORT => ["ZUGFeRD-invoice.xml", "urn:ferd:pdfa:CrossIndustryDocument:invoice:1p0#", "zf"],
      Profile::ZUGFERD_RC_BASIC => ["ZUGFeRD-invoice.xml", "urn:ferd:pdfa:invoice:rc#", "zf"]
    }.each do |profile, (file_name, namespace, prefix)|
      assert_equal [file_name, namespace, prefix], [profile.file_name, profile.namespace_uri, profile.prefix],
        profile.inspect
    end
  end

  def test_writes_the_conformance_level_into_the_xmp
    assert_equal "COMFORT", Profile::ZUGFERD_RC_COMFORT.xmp_conformance_level
    assert_equal "EXTENDED", Profile::ZUGFERD_1_0_EXTENDED.xmp_conformance_level
    assert_equal "XRECHNUNG", Profile::ZUGFERD_2_1_XRECHNUNG.xmp_conformance_level
  end

  def test_names_the_schema_after_the_family
    assert_equal "Factur-X PDFA Extension Schema", Profile::ZUGFERD_2_1_BASIC.schema_name
    assert_equal "ZUGFeRD PDFA Extension Schema", Profile::ZUGFERD_2_0_BASIC.schema_name
  end

  # Factur-X 1.07.2, 6.2.2.
  def test_relates_minimum_and_basic_wl_as_data
    assert_equal :Data, Profile::ZUGFERD_2_1_MINIMUM.af_relationship
    assert_equal :Data, Profile::ZUGFERD_2_0_BASIC_WL.af_relationship
    assert_equal :Alternative, Profile::ZUGFERD_2_1_EN16931.af_relationship
    assert_equal :Alternative, Profile::ZUGFERD_1_0_BASIC.af_relationship
  end

  # The combinations that exist: six levels for 2.1 and 2.0, three for 1.0 and rc
  def test_the_profiles_are_the_combinations_that_exist
    levels = ->(version) { Profile::ALL.select { |profile| profile.version == version }.map(&:conformance_level) }

    assert_equal ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"], levels.call("2p1")
    assert_equal ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"], levels.call("2p0")
    assert_equal %w[BASIC COMFORT EXTENDED], levels.call("1p0")
    assert_equal %w[BASIC COMFORT EXTENDED], levels.call("rc")
  end

  # A closed set: no profile of one's own, and no changed copy
  def test_the_profiles_are_a_closed_set
    assert_raises(NoMethodError) { Profile.new(version: "1p0", conformance_level: "EN 16931") }
    assert_raises(NoMethodError) { Profile[version: "9p9", conformance_level: "EN 16931"] }
    assert_raises(NoMethodError) { Profile::ZUGFERD_2_1_BASIC.with(conformance_level: "FANTASY") }
    assert Profile::ALL.frozen?
    assert Profile::ALL.all?(&:frozen?)
  end

  def test_check_takes_a_profile_only
    assert_same Profile::ZUGFERD_2_1_BASIC, Profile.check(Profile::ZUGFERD_2_1_BASIC)
    ["EN 16931", :en16931, nil].each do |other|
      error = assert_raises(ArgumentError) { Profile.check(other) }
      assert_match "Profile::ALL", error.message
    end
  end
end
