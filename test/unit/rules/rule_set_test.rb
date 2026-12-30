require "test_helper"

class RuleSetTest < Minitest::Test
  Rules = Zugpferd::Rules
  RuleSet = Rules::RuleSet
  Level = Rules::Level
  Specification = Zugpferd::Specification
  UNIT = Rules::CodeList::UNIT.at("BT-130")

  def test_the_generated_file_matches_kosit_and_the_schematron
    load File.expand_path("../../../bin/generate-rule-sets", __dir__)
    skip "run bin/setup-schemas" unless RuleSetGenerator.sources?(SCHEMAS_PATH)

    assert_equal RuleSetGenerator.file(SCHEMAS_PATH), File.read(File.expand_path("../../../#{RuleSetGenerator::PATH}", __dir__)),
      "#{RuleSetGenerator::PATH} is out of date, run bin/generate-rule-sets"
  end

  def test_a_rule_is_fatal_unless_the_set_says_otherwise
    assert_equal Level::FATAL, RuleSet.for(Specification::EN16931).level(UNIT)
    assert_equal Level::WARNING, RuleSet.for(Specification::XRECHNUNG_3_0).level(UNIT)
    assert_equal Level::FATAL, RuleSet.for(Specification::XRECHNUNG_3_0).level(Rules::Mandatory::NUMBER)
  end

  def test_a_specification_without_a_set_has_that_of_en16931
    [nil, Specification::ZUGFERD_BASIC, Specification::PEPPOL_BILLING_3_0].each do |specification|
      assert_same RuleSet::EN16931, RuleSet.for(specification)
    end
  end

  def test_an_additional_code_list_is_asked_next_to_the_one_of_en16931
    list = Rules::CodeList::PARTY_IDENTIFIER_SCHEME

    assert_equal [list], RuleSet::XRECHNUNG_3_0.code_lists(list)
    assert_equal [list, Rules::CodeList::XRECHNUNG_3_0_EXTENSION_PARTY_IDENTIFIER_SCHEME],
      RuleSet::XRECHNUNG_3_0_EXTENSION.code_lists(list)
  end

  # What the builder refuses at a single value, without the target, has to
  # be fatal for every specification
  def test_no_level_differs_for_a_rule_asked_without_the_target
    sets = [RuleSet::EN16931, *RuleSet::BY_SPECIFICATION.values]
    asked = [*Rules::Mandatory::ALL, *Rules::Amounts::ALL, *Rules::VatCategory.rules, Rules::Values::NET_PRICE, Rules::Values::INVOICING_PERIOD,
      Rules::Values::INVOICING_PERIOD_ORDER, Rules::Values::LINE_PERIOD, Rules::Values::LINE_PERIOD_ORDER,
      Rules::Values::SELLER_IDENTIFICATION, Rules::Values::PAYMENT_ACCOUNT]

    asked.product(sets).each { |rule, set| assert_equal Level::FATAL, set.level(rule), rule.ids.first }
  end

  def test_sets_and_levels_are_closed
    assert_raises(NoMethodError) { RuleSet.new(levels: {}, additional_code_lists: {}) }
    assert_raises(NoMethodError) { RuleSet::EN16931.with(levels: {}) }
    assert_raises(NoMethodError) { Level.new(name: "error") }
    assert_raises(NoMethodError) { Level::FATAL.with(name: "error") }
  end
end
