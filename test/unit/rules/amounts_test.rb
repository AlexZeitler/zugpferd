require "test_helper"

class AmountsTest < Minitest::Test
  Amounts = Zugpferd::Rules::Amounts

  SCHEMATRONS = %w[
    schematron/cen/ubl/schematron/abstract/EN16931-model.sch schematron/cen/cii/schematron/abstract/EN16931-CII-model.sch
  ].freeze

  # Each BR-DEC rule of the Schematron, with the business term its text names
  def test_are_the_rules_of_the_schematron
    SCHEMATRONS.each do |path|
      file = File.join(SCHEMAS_PATH, path)
      skip "run bin/setup-schemas" unless File.exist?(file)

      asserts = Nokogiri::XML(File.read(file)).remove_namespaces!.xpath("//assert[starts-with(@id, 'BR-DEC-')]")
      expected = asserts.map { |assert| [assert["id"], assert.text[/\((BT-\d+)\)/, 1]] }

      assert_equal expected.sort, Amounts::ALL.map { |rule| [*rule.ids, rule.business_term] }.sort, path
    end
  end

  def test_finds_a_third_decimal
    finding = Amounts::LINE_NET.finding(BigDecimal("10.005"))

    assert_equal [Amounts::LINE_NET, "BT-131", "10.005"], [finding.rule, finding.business_term, finding.value]
    assert_equal 'BT-131: an amount has at most 2 decimals (BR-DEC-23), got "10.005"', finding.message
    assert_nil Amounts::LINE_NET.finding(BigDecimal("10.010"))
    assert_nil Amounts::LINE_NET.finding(nil)
  end
end
