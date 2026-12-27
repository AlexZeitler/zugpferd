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
