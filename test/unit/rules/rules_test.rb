require "test_helper"

# Every rule with values that keep it and values that break it, without the
# Schematron: test/integration/rules_test.rb compares them with it.
class RulesTest < Minitest::Test
  Rules = Zugpferd::Rules
  UBL = Zugpferd::SyntaxBinding::UBL_2_1
  CII = Zugpferd::SyntaxBinding::CII_D16B

  Period = Zugpferd::Document::Period
  Seller = Data.define(:identifiers, :legal_registration_id, :vat_identifier)
  Transfer = Data.define(:account_id, :account_name, :payment_service_provider_id)
  Card = Data.define(:card_account_id, :card_holder_name)
  Reason = Data.define(:exemption_reason, :exemption_reason_code)

  JANUARY = Date.new(2024, 1, 1)
  FEBRUARY = Date.new(2024, 2, 1)

  # Kept and broken values of the mandatory rules
  TEXT = [["x"], [nil, "", "  "]].freeze
  THING = [[Object.new], [nil]].freeze
  AMOUNT = [[BigDecimal(0), BigDecimal(-1)], [nil]].freeze

  MANDATORY = {
    SPECIFICATION: TEXT, NUMBER: TEXT, ISSUE_DATE: [[JANUARY], [nil]], TYPE_CODE: TEXT, CURRENCY: TEXT,
    SELLER_NAME: TEXT, BUYER_NAME: TEXT, SELLER_ADDRESS: THING, SELLER_COUNTRY: TEXT, BUYER_ADDRESS: THING,
    BUYER_COUNTRY: TEXT, LINE_NET_TOTAL: AMOUNT, TOTAL_WITHOUT_VAT: AMOUNT, TOTAL_WITH_VAT: AMOUNT,
    AMOUNT_DUE: AMOUNT, LINES: [[[:line]], [[], nil]], LINE_ID: TEXT, QUANTITY: AMOUNT, UNIT: TEXT, LINE_NET: AMOUNT,
    ITEM_NAME: TEXT, NET_PRICE: AMOUNT, ALLOWANCE: AMOUNT, CHARGE: AMOUNT, TAXABLE: AMOUNT, CATEGORY_VAT: AMOUNT,
    CATEGORY_CODE: TEXT, DELIVER_TO_COUNTRY: TEXT, LINE_VAT_CATEGORY: TEXT, NOTE: TEXT
  }.freeze

  PERIOD_GIVEN = [
    [Period.new(start_date: JANUARY, end_date: nil), Period.new(start_date: nil, end_date: JANUARY)],
    [Period.new(start_date: nil, end_date: nil)]
  ].freeze
  PERIOD_ORDER = [
    [Period.new(start_date: JANUARY, end_date: FEBRUARY), Period.new(start_date: JANUARY, end_date: JANUARY),
      Period.new(start_date: JANUARY, end_date: nil)],
    [Period.new(start_date: FEBRUARY, end_date: JANUARY)]
  ].freeze

  LINE_AMOUNTS = lambda do |net_amount, slack|
    Rules::Values::LineAmounts.new(net_amount: BigDecimal(net_amount), expected: BigDecimal(10), slack: BigDecimal(slack))
  end

  VALUES = {
    NET_PRICE: [[BigDecimal(0), BigDecimal("0.00125"), nil], [BigDecimal("-0.01")]],
    INVOICING_PERIOD: PERIOD_GIVEN, LINE_PERIOD: PERIOD_GIVEN,
    INVOICING_PERIOD_ORDER: PERIOD_ORDER, LINE_PERIOD_ORDER: PERIOD_ORDER,
    SELLER_IDENTIFICATION: [
      [Seller.new(identifiers: [:one], legal_registration_id: nil, vat_identifier: nil),
        Seller.new(identifiers: [], legal_registration_id: "HRB 1", vat_identifier: nil),
        Seller.new(identifiers: [], legal_registration_id: nil, vat_identifier: "DE1")],
      [Seller.new(identifiers: [], legal_registration_id: nil, vat_identifier: nil)]
    ],
    PAYMENT_ACCOUNT: [
      [Transfer.new(account_id: "DE1", account_name: "x", payment_service_provider_id: "y"),
        Transfer.new(account_id: nil, account_name: nil, payment_service_provider_id: nil)],
      [Transfer.new(account_id: nil, account_name: "x", payment_service_provider_id: nil),
        Transfer.new(account_id: nil, account_name: nil, payment_service_provider_id: "y")]
    ],
    PAYMENT_CARD: [
      [Card.new(card_account_id: "1234", card_holder_name: "x"), Card.new(card_account_id: nil, card_holder_name: nil)],
      [Card.new(card_account_id: nil, card_holder_name: "x")]
    ],
    LINE_PERIOD_START: [
      [[JANUARY, JANUARY], [FEBRUARY, JANUARY], [nil, JANUARY], [JANUARY, nil]].map { |line, invoicing|
        Rules::Values::LinePeriods.new(line: Period.new(start_date: line, end_date: nil), invoicing: Period.new(start_date: invoicing, end_date: nil))
      } + [Rules::Values::LinePeriods.new(line: Period.new(start_date: JANUARY, end_date: nil), invoicing: nil)],
      [Rules::Values::LinePeriods.new(line: Period.new(start_date: JANUARY, end_date: nil), invoicing: Period.new(start_date: FEBRUARY, end_date: nil))]
    ],
    LINE_NET_AMOUNT: [
      [["10.02", "0.02"], ["9.98", "0.02"], ["10.5", "0.5"]].map { |net, slack| LINE_AMOUNTS.call(net, slack) },
      [["10.03", "0.02"], ["9.97", "0.02"], ["10.51", "0.5"]].map { |net, slack| LINE_AMOUNTS.call(net, slack) }
    ]
  }.freeze

  # Rates that fit a category, and that do not, per syntax
  POSITIVE = [[7, "0.1"], [0, -1, nil]].freeze
  ZERO = [[0], [7, -1, nil]].freeze
  ZERO_OR_MORE = [[0, 7], [-1, nil]].freeze
  RATES = {
    STANDARD: {UBL => POSITIVE, CII => POSITIVE}, ZERO_RATED: {UBL => ZERO, CII => ZERO}, EXEMPT: {UBL => ZERO, CII => ZERO},
    REVERSE_CHARGE: {UBL => ZERO, CII => ZERO}, INTRA_COMMUNITY: {UBL => ZERO, CII => ZERO}, EXPORT: {UBL => ZERO, CII => ZERO},
    NOT_SUBJECT: {UBL => [[nil], [0, 7]], CII => [[nil], [0, 7]]},
    CANARY_ISLANDS: {UBL => ZERO_OR_MORE, CII => POSITIVE},
    CEUTA_AND_MELILLA: {UBL => ZERO_OR_MORE, CII => ZERO_OR_MORE}
  }.freeze
  WITH_REASON = %i[EXEMPT REVERSE_CHARGE INTRA_COMMUNITY EXPORT NOT_SUBJECT].freeze

  {Rules::Mandatory => MANDATORY, Rules::Values => VALUES}.each do |group, cases|
    cases.each do |name, (kept, broken)|
      define_method("test_#{name.downcase}_of_#{group.name.split("::").last.downcase}") do
        assert_rule group.const_get(name), kept, broken
      end
    end

    # A rule added without a case here fails
    define_method("test_every_rule_of_#{group.name.split("::").last.downcase}_has_a_case") do
      assert_equal group.constants.select { |name| group.const_get(name).is_a?(Rules::Rule) }.sort, cases.keys.sort
    end
  end

  Rules::Amounts::ALL.each do |rule|
    define_method("test_amount_#{rule.ids.first}") do
      assert_rule rule, [nil, BigDecimal(0), BigDecimal("10.01"), BigDecimal("-10.010")], [BigDecimal("10.005"), BigDecimal("-0.001")]
    end
  end

  RATES.each do |name, by_syntax|
    define_method("test_rate_of_#{name.downcase}") do
      category = Rules::VatCategory.const_get(name)
      Rules::VatCategory::PLACES.each do |place|
        rule = category.rate_rule(place)

        assert_equal ["#{category.prefix}-#{place.number}"], rule.ids
        by_syntax.each do |syntax, (kept, broken)|
          kept.each { |rate| assert rule.kept_by?(rate && BigDecimal(rate), syntax), "#{rate.inspect} in #{syntax}" }
          broken.each { |rate| refute rule.kept_by?(rate && BigDecimal(rate), syntax), "#{rate.inspect} in #{syntax}" }
        end
      end
    end

    define_method("test_exemption_reason_of_#{name.downcase}") do
      none = Reason.new(exemption_reason: nil, exemption_reason_code: nil)
      given = [Reason.new(exemption_reason: "x", exemption_reason_code: nil), Reason.new(exemption_reason: nil, exemption_reason_code: "VATEX-EU-O")]
      kept, broken = WITH_REASON.include?(name) ? [given, [none]] : [[none], given]

      assert_rule Rules::VatCategory.const_get(name).exemption_rule, kept, broken
    end

    define_method("test_breakdown_of_#{name.downcase}") do
      assert_rule Rules::VatCategory.const_get(name).breakdown_rule, [[:same, :same], []], [[:one, :other]]
    end
  end

  def test_every_vat_category_has_a_case
    assert_equal Rules::VatCategory::ALL.map(&:code).sort, RATES.keys.map { |name| Rules::VatCategory.const_get(name).code }.sort
    assert_nil Rules::VatCategory.for("B")
    assert_nil Rules::VatCategory.for(nil)
  end

  Rules::CodeList::ALL.each do |list|
    define_method("test_code_list_#{list.id}") do
      rule = list.at("BT-0")
      [UBL, CII].each do |syntax|
        list.codes(syntax).each { |code| assert rule.kept_by?(code, syntax), "#{code} in #{syntax}" }
        assert rule.kept_by?(nil, syntax)
        ["", "no such code", list.codes(syntax).first(2).join(" ")].each { |code| refute rule.kept_by?(code, syntax), "#{code.inspect} in #{syntax}" }
      end
    end
  end

  # BR-CO-17: 1.00 apart is too far in UBL, and not in CII
  def test_vat_amount_of_a_category
    [UBL, CII].each do |syntax|
      {["19", 19] => true, ["19.99", 19] => true, ["18.01", 19] => true, ["-19", 19] => true, ["20.01", 19] => false, ["17.99", 19] => false,
       ["0", 0] => true, ["0.49", 0] => true, ["0.5", 0] => false, ["-0.5", 0] => true, ["-0.51", 0] => false,
       ["0.4", nil] => true, ["1", nil] => false, ["0.4", "0.4"] => true, [nil, 19] => true}.each do |(tax_amount, rate), kept|
        assert_equal kept, vat_amount_kept?(tax_amount, rate, syntax), "#{tax_amount.inspect} at #{rate.inspect} in #{syntax}"
      end
    end
    refute vat_amount_kept?("20", 19, UBL)
    assert vat_amount_kept?("20", 19, CII)
  end

  # Without a syntax a value is refused only if every syntax refuses it
  def test_a_rule_that_differs_per_syntax
    rule = Rules::VatCategory::CANARY_ISLANDS.rate_rule(Rules::VatCategory::LINE)

    assert_nil rule.finding(BigDecimal(0))
    assert_nil rule.finding(BigDecimal(0), UBL)
    assert_equal ["BR-AF-05"], rule.finding(BigDecimal(0), CII).rule.ids
    assert rule.finding(BigDecimal(-1))
  end

  def test_a_rule_of_one_syntax_does_not_hold_in_the_other
    rule = Rules::Rule.new(ids: ["X"], business_term: "BT-0", requirement: "x",
      conditions: [Rules::Condition.new(syntaxes: [UBL]) { |value| value == 1 }])

    refute rule.kept_by?(2, UBL)
    assert rule.kept_by?(2, CII)
  end

  def test_a_finding_says_what_is_wrong
    finding = Rules::CodeList::UNIT.at("BT-130").finding("Stk", UBL)

    assert_equal ["BT-130", "Stk"], [finding.business_term, finding.value]
    assert_equal 'BT-130: a code of its code list (BR-CL-23), got "Stk"', finding.message
    assert_instance_of Zugpferd::BusinessRuleError, finding.to_error
  end

  private

  # Of a taxable amount of 100.00
  def vat_amount_kept?(tax_amount, rate, syntax)
    amount = Rules::CategoryAmount.new(tax_amount: tax_amount && BigDecimal(tax_amount), taxable_amount: BigDecimal(100), rate: rate && BigDecimal(rate))
    Rules::CategoryAmount::RULE.kept_by?(amount, syntax)
  end

  def assert_rule(rule, kept, broken)
    refute_empty kept
    refute_empty broken
    [UBL, CII].each do |syntax|
      kept.each { |value| assert_nil rule.finding(value, syntax), "#{value.inspect} in #{syntax}" }
      broken.each do |value|
        finding = rule.finding(value, syntax)

        assert finding, "#{value.inspect} in #{syntax}"
        assert_equal [rule, rule.business_term], [finding.rule, finding.business_term]
        refute_empty finding.requirement
      end
    end
  end
end
