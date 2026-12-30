require "test_helper"

# The rules of the values of an outgoing document: Amount, UnitPrice,
# VatCategory, the periods and the net amount of a line. Each raises
# BusinessRuleError with the rules of EN 16931 or XRechnung it applies.
class OutgoingValueRulesTest < Minitest::Test
  Outgoing = Zugpferd::Outgoing

  # Amount

  # BR-33, BR-38, BR-42, BR-44 and BR-CO-21 to BR-CO-24
  def test_allowances_and_charges_need_a_reason_or_a_reason_code
    standard = Outgoing::VatCategory.standard(19)
    {
      [Outgoing::AllowanceCharge, false] => [%w[BR-33 BR-CO-21], "BT-97/BT-98"],
      [Outgoing::AllowanceCharge, true] => [%w[BR-38 BR-CO-22], "BT-104/BT-105"],
      [Outgoing::LineAllowanceCharge, false] => [%w[BR-42 BR-CO-23], "BT-139/BT-140"],
      [Outgoing::LineAllowanceCharge, true] => [%w[BR-44 BR-CO-24], "BT-144/BT-145"]
    }.each do |(klass, charge), (rules, business_term)|
      attributes = {charge: charge, amount: "10.00"}
      attributes[:vat_category] = standard if klass == Outgoing::AllowanceCharge
      error = assert_raises(Zugpferd::BusinessRuleError) { klass.new(**attributes, reason: " ") }

      assert_equal [rules, business_term], [error.rules, error.business_term]
      assert klass.new(**attributes, reason_code: charge ? "FC" : "95")
    end
  end

  # PEPPOL-EN16931-R040 to R042, with the slack of 0.02 the Schematron of
  # XRechnung allows; findings, which the document decides by BT-24
  def test_allowances_and_charges_find_an_amount_that_does_not_fit_their_base_amount_and_percentage
    findings = ->(**attributes) do
      Outgoing::LineAllowanceCharge.new(charge: false, reason: "Discount", **attributes).findings
        .map { |finding| [finding.rule, finding.business_term] }
    end

    assert_equal [["PEPPOL-EN16931-R041", "BT-137"]], findings.call(amount: "10.00", percentage: 10)
    assert_equal [["PEPPOL-EN16931-R042", "BT-138"]], findings.call(amount: "10.00", base_amount: "100.00")
    assert_equal [["PEPPOL-EN16931-R040", "BT-136"]], findings.call(amount: "11.00", base_amount: "100.00", percentage: 10)

    assert_empty findings.call(amount: "10.00", base_amount: "100.00", percentage: 10)
    assert_empty findings.call(amount: "3.35", base_amount: "33.33", percentage: 10)
  end

  # BT-22 is mandatory in BG-1
  def test_invoice_note_refuses_a_note_without_text
    [nil, "", "  "].each do |content|
      error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::InvoiceNote.new(content: content) }
      assert_equal "BT-22", error.business_term
    end
  end

  def test_amount_takes_up_to_two_decimals
    assert_equal BigDecimal("10.01"), Outgoing::Amount.coerce("BT-131", "10.01")
    assert_equal BigDecimal(10), Outgoing::Amount.coerce("BT-131", 10)
  end

  def test_amount_takes_trailing_zeros
    assert_equal BigDecimal(10), Outgoing::Amount.coerce("BT-131", "10.000")
  end

  def test_amount_refuses_a_third_decimal_with_its_rule
    error = assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::Amount.coerce("BT-131", BigDecimal("3.335") * 3)
    end

    assert_equal ["BR-DEC-23"], error.rules
    assert_equal "BT-131", error.business_term
    assert_equal "10.005", error.value
  end

  def test_amount_names_the_rule_of_each_business_term
    {"BT-92" => "BR-DEC-01", "BT-115" => "BR-DEC-18", "BT-142" => "BR-DEC-28"}.each do |business_term, rule|
      error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::Amount.coerce(business_term, "0.001") }

      assert_equal [rule], error.rules
    end
  end

  def test_amount_takes_nil_only_if_not_required
    assert_nil Outgoing::Amount.coerce("BT-113", nil, required: false)
    assert_raises(ArgumentError) { Outgoing::Amount.coerce("BT-131", nil) }
  end

  def test_amount_refuses_a_business_term_that_is_no_amount
    assert_raises(KeyError) { Outgoing::Amount.coerce("BT-146", "1") }
  end

  # UnitPrice

  def test_unit_price_takes_any_number_of_decimals
    assert_equal BigDecimal("0.00125"), Outgoing::UnitPrice.coerce("BT-146", "0.00125")
    assert_equal BigDecimal(0), Outgoing::UnitPrice.coerce("BT-146", 0)
  end

  def test_unit_price_refuses_a_negative_price
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::UnitPrice.coerce("BT-146", "-5") }

    assert_equal ["BR-27"], error.rules
    assert_equal "BT-146", error.business_term
  end

  # VatCategory

  def test_vat_category_takes_what_each_code_requires
    [
      {code: "S", rate: 19}, {code: "Z", rate: 0},
      {code: "E", rate: 0, exemption_reason_code: "VATEX-EU-132"},
      {code: "AE", rate: 0, exemption_reason: "Reverse charge"},
      {code: "K", rate: 0, exemption_reason_code: "VATEX-EU-IC"},
      {code: "G", rate: 0, exemption_reason_code: "VATEX-EU-G"},
      {code: "O", exemption_reason: "Not subject to VAT"},
      {code: "L", rate: 7}, {code: "M", rate: 0}, {code: "M", rate: 4}
    ].each do |attributes|
      category = Outgoing::VatCategory.new(**attributes)

      assert_equal attributes[:code], category.code
    end
  end

  def test_vat_category_refuses_a_rate_that_does_not_fit_the_code
    {
      {code: "S", rate: 0} => "BR-S", {code: "S"} => "BR-S",
      {code: "Z", rate: 7} => "BR-Z",
      {code: "E", rate: 19, exemption_reason: "x"} => "BR-E",
      {code: "O", rate: 0, exemption_reason: "x"} => "BR-O",
      {code: "L", rate: 0} => "BR-AF",
      {code: "M", rate: -1} => "BR-AG"
    }.each do |attributes, prefix|
      error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.new(**attributes) }

      assert_equal %W[#{prefix}-05 #{prefix}-06 #{prefix}-07], error.rules, attributes.inspect
    end
  end

  def test_vat_category_requires_an_exemption_reason_where_the_code_does
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.new(code: "K", rate: 0) }

    assert_equal ["BR-IC-10"], error.rules
    assert_equal "BT-120/BT-121", error.business_term
  end

  def test_vat_category_refuses_an_exemption_reason_where_the_code_does
    error = assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::VatCategory.new(code: "S", rate: 19, exemption_reason: "Exempt")
    end

    assert_equal ["BR-S-10"], error.rules
  end

  def test_vat_category_refuses_an_unknown_code
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.new(code: "X", rate: 0) }

    assert_equal %w[BR-CL-17 BR-CL-18], error.rules
  end

  def test_vat_category_refuses_split_payment_saying_why
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.new(code: "B", rate: 22) }

    assert_equal ["BR-B-01"], error.rules
    assert_match(/domestic Italian invoices only/, error.message)
  end

  def test_vat_categories_with_the_same_values_are_equal
    assert_equal Outgoing::VatCategory.new(code: "S", rate: "19"), Outgoing::VatCategory.new(code: "S", rate: 19.0)
    refute_equal Outgoing::VatCategory.new(code: "S", rate: 19), Outgoing::VatCategory.new(code: "S", rate: 7)
    assert_equal 1, [Outgoing::VatCategory.new(code: "S", rate: 19), Outgoing::VatCategory.new(code: "S", rate: 19)].uniq.size
  end

  def test_named_constructors_give_the_code_and_its_rate
    {
      Outgoing::VatCategory.standard(19) => ["S", BigDecimal(19)],
      Outgoing::VatCategory.zero_rated => ["Z", BigDecimal(0)],
      Outgoing::VatCategory.exempt(reason_code: "VATEX-EU-132") => ["E", BigDecimal(0)],
      Outgoing::VatCategory.reverse_charge(reason_code: "VATEX-EU-AE") => ["AE", BigDecimal(0)],
      Outgoing::VatCategory.intra_community(reason_code: "VATEX-EU-IC") => ["K", BigDecimal(0)],
      Outgoing::VatCategory.export(reason_code: "VATEX-EU-G") => ["G", BigDecimal(0)],
      Outgoing::VatCategory.not_subject(reason: "Not subject to VAT") => ["O", nil],
      Outgoing::VatCategory.canary_islands(7) => ["L", BigDecimal(7)],
      Outgoing::VatCategory.ceuta_and_melilla(4) => ["M", BigDecimal(4)]
    }.each do |category, (code, rate)|
      assert_equal [code, rate], [category.code, category.rate]
    end
  end

  def test_named_constructors_apply_the_rules
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.exempt }

    assert_equal ["BR-E-10"], error.rules
    assert_raises(Zugpferd::BusinessRuleError) { Outgoing::VatCategory.standard(0) }
  end

  def test_with_applies_the_rules_again
    standard = Outgoing::VatCategory.standard(19)

    assert_equal BigDecimal(7), standard.with(rate: 7).rate
    assert_raises(Zugpferd::BusinessRuleError) { standard.with(rate: 0) }
    assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::InvoicingPeriod.new(start_date: Date.new(2024, 6, 1)).with(end_date: Date.new(2024, 5, 31))
    end
  end

  def test_values_take_part_in_pattern_matching
    matched = case Outgoing::VatCategory.exempt(reason_code: "VATEX-EU-132")
    in {code: "E", exemption_reason_code:} then exemption_reason_code
    end

    assert_equal "VATEX-EU-132", matched
    assert_equal({start_date: Date.new(2024, 6, 1), end_date: nil}, Outgoing::InvoiceLinePeriod.new(start_date: Date.new(2024, 6, 1)).to_h)
  end

  def test_values_are_frozen
    assert Outgoing::VatCategory.standard(19).frozen?
    assert Outgoing::InvoicingPeriod.new(end_date: Date.new(2024, 6, 30)).frozen?
  end

  # InvoicingPeriod and InvoiceLinePeriod

  PERIODS = {
    Outgoing::InvoicingPeriod => {missing: "BR-CO-19", order: "BR-29", end_term: "BT-74"},
    Outgoing::InvoiceLinePeriod => {missing: "BR-CO-20", order: "BR-30", end_term: "BT-135"}
  }.freeze

  def test_periods_take_one_date_or_both
    PERIODS.each_key do |period_class|
      assert_equal Date.new(2024, 1, 1), period_class.new(start_date: Date.new(2024, 1, 1)).start_date
      assert_equal Date.new(2024, 1, 31), period_class.new(end_date: Date.new(2024, 1, 31)).end_date
      assert period_class.new(start_date: Date.new(2024, 1, 1), end_date: Date.new(2024, 1, 1))
    end
  end

  def test_periods_refuse_no_date_with_their_own_rule
    PERIODS.each do |period_class, rules|
      error = assert_raises(Zugpferd::BusinessRuleError) { period_class.new }

      assert_equal [rules[:missing]], error.rules, period_class.name
    end
  end

  def test_periods_refuse_an_end_before_the_start_with_their_own_rule
    PERIODS.each do |period_class, rules|
      error = assert_raises(Zugpferd::BusinessRuleError) do
        period_class.new(start_date: Date.new(2024, 2, 1), end_date: Date.new(2024, 1, 31))
      end

      assert_equal [rules[:order]], error.rules, period_class.name
      assert_equal rules[:end_term], error.business_term
      assert_equal "2024-01-31", error.value
    end
  end

  # Line: the net amount against quantity, price, allowances and charges (PEPPOL-EN16931-R120)

  def test_line_takes_a_net_amount_within_the_slack
    # 3 x 3.335 = 10.005, rounded either way
    %w[10.00 10.01 9.99 10.02].each do |net_amount|
      line = Outgoing::Line.new(id: "1", quantity: 3, unit_code: "C62", net_amount: net_amount, net_price: "3.335",
        item_name: "Item", vat_category: Outgoing::VatCategory.standard(19))

      assert_equal BigDecimal(net_amount), line.net_amount
    end
  end

  def test_line_takes_the_price_base_quantity_allowances_and_charges_into_the_net_amount
    # 30 x 33.348 / 10 = 100.044, - 10.00 + 2.00
    line = Outgoing::Line.new(
      id: "1", quantity: 30, unit_code: "C62", net_amount: "92.04", net_price: "33.348", price_base_quantity: 10,
      item_name: "Screws", vat_category: Outgoing::VatCategory.standard(19),
      allowance_charges: [Outgoing::LineAllowanceCharge.new(charge: false, amount: "10.00", reason: "Discount"),
        Outgoing::LineAllowanceCharge.new(charge: true, amount: "2.00", reason: "Packing")]
    )

    assert_equal BigDecimal("92.04"), line.net_amount
  end

  def test_line_finds_a_net_amount_outside_the_slack
    line = Outgoing::Line.new(id: "1", quantity: 10, unit_code: "C62", net_amount: "900.00", net_price: "100.00",
      item_name: "Item", vat_category: Outgoing::VatCategory.standard(19))

    assert_equal [["PEPPOL-EN16931-R120", "BT-131", "900.0"]],
      line.findings.map { |finding| [finding.rule, finding.business_term, finding.value] }
    assert_match(/\Aline 1: /, line.findings.first.requirement)
  end

  # With 0, the price per unit is undefined: R121, and no R120, which would divide by it
  def test_line_finds_a_price_base_quantity_that_is_not_above_zero
    [0, -1].each do |base_quantity|
      line = Outgoing::Line.new(id: "1", quantity: 2, unit_code: "C62", net_amount: "20.00", net_price: "10.00",
        price_base_quantity: base_quantity, item_name: "Item", vat_category: Outgoing::VatCategory.standard(19))

      assert_equal [["PEPPOL-EN16931-R121", "BT-149"]], line.findings.map { |finding| [finding.rule, finding.business_term] }
    end
  end

  # The findings of a line's allowances and charges name the line
  def test_line_names_itself_in_the_findings_of_its_allowances_and_charges
    line = Outgoing::Line.new(id: "7", quantity: 1, unit_code: "C62", net_amount: "89.00", net_price: "100.00",
      item_name: "Item", vat_category: Outgoing::VatCategory.standard(19),
      allowance_charges: [Outgoing::LineAllowanceCharge.new(charge: false, amount: "11.00", base_amount: "100.00",
        percentage: 10, reason: "Discount")])

    assert_equal [["PEPPOL-EN16931-R040", "line 7: the amount of the allowance"]],
      line.findings.map { |finding| [finding.rule, finding.requirement[0, 35]] }
  end
end
