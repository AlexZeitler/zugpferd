require "test_helper"

# Rules.check against the CEN Schematron, in UBL and CII. For each change
# that breaks a rule, both find the same rules, of those Rules has: none is
# missing, and none is made up. And Rules finds nothing in the invoices of
# the XRechnung test suite that the Schematron does not.
class RulesIntegrationTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include CodeMutations

  Rules = Zugpferd::Rules
  Model = Zugpferd::Model

  RULE_SETS = {
    Zugpferd::SyntaxBinding::UBL_2_1 => :cen_ubl,
    Zugpferd::SyntaxBinding::CII_D16B => :cen_cii
  }.freeze

  PEPPOL = [Rules::Values::LINE_PERIOD_START, Rules::Values::LINE_NET_AMOUNT].freeze
  KNOWN = (Rules::DocumentCheck::RULES - PEPPOL).flat_map(&:ids).freeze

  # Rules the Schematron reports on top, for the same mistake: the invoice
  # currency (BT-5) is also the currency of every amount, BR-DEC-15 looks for
  # BT-111 in the VAT accounting currency (BT-6), a missing price is not
  # 0 or more either, and without an amount BR-CO-17 has nothing to compare
  FOLLOW_UPS = {"BT-5" => %w[BR-CL-03], "BT-6" => %w[BR-DEC-15], "no BT-146" => %w[BR-27],
                "no BT-116" => %w[BR-CO-17], "no BT-117" => %w[BR-CO-17]}.freeze

  def test_finds_the_codes_and_decimals_the_schematron_finds
    assert_same_rules(code_mutations.merge("BT-131" => ->(invoice) { invoice.line_items.first.line_extension_amount = "10.005" }))
  end

  def test_finds_the_missing_values_the_schematron_finds
    assert_same_rules(
      "no BT-24" => ->(invoice) { invoice.customization_id = nil },
      "no BT-1" => ->(invoice) { invoice.number = nil },
      "blank BT-1" => ->(invoice) { invoice.number = " " },
      "no BT-2" => ->(invoice) { invoice.issue_date = nil },
      "no BT-27" => ->(invoice) { invoice.seller.name = nil },
      "no BG-5" => ->(invoice) { invoice.seller.postal_address = nil },
      "no BT-40" => ->(invoice) { invoice.seller.postal_address.country_code = nil },
      "no BT-44" => ->(invoice) { invoice.buyer.name = nil },
      "no BG-8" => ->(invoice) { invoice.buyer.postal_address = nil },
      "no BT-55" => ->(invoice) { invoice.buyer.postal_address.country_code = nil },
      "no BT-80" => ->(invoice) { invoice.delivery = Model::Delivery.new(deliver_to_address: Model::DeliverToAddress.new(country_code: nil, city_name: "Bonn")) },
      "no BT-106" => ->(invoice) { invoice.monetary_totals.line_extension_amount = nil },
      "no BT-109" => ->(invoice) { invoice.monetary_totals.tax_exclusive_amount = nil },
      "no BT-112" => ->(invoice) { invoice.monetary_totals.tax_inclusive_amount = nil },
      "no BT-115" => ->(invoice) { invoice.monetary_totals.payable_amount = nil },
      "no BG-25" => ->(invoice) { invoice.line_items = [] },
      "no BT-126" => ->(invoice) { invoice.line_items.first.id = nil },
      "no BT-129" => ->(invoice) { invoice.line_items.first.invoiced_quantity = nil },
      "no BT-130" => ->(invoice) { invoice.line_items.first.unit_code = nil },
      "no BT-131" => ->(invoice) { invoice.line_items.first.line_extension_amount = nil },
      "no BT-153" => ->(invoice) { invoice.line_items.first.item.name = nil },
      "no BT-146" => ->(invoice) { invoice.line_items.first.price.amount = nil },
      "no BT-151" => ->(invoice) { invoice.line_items.first.item.tax_category = nil },
      "no BT-116" => ->(invoice) { invoice.tax_breakdown.subtotals.first.taxable_amount = nil },
      "no BT-117" => ->(invoice) { invoice.tax_breakdown.subtotals.first.tax_amount = nil },
      "no BT-118" => ->(invoice) { invoice.tax_breakdown.subtotals.first.category_code = nil },
      "no BT-92" => ->(invoice) { invoice.allowance_charges << allowance_charge(false).tap { |entry| entry.amount = nil } },
      "no BT-99" => ->(invoice) { invoice.allowance_charges << allowance_charge(true).tap { |entry| entry.amount = nil } }
    )
  end

  def test_finds_the_values_that_do_not_fit_as_the_schematron_does
    assert_same_rules(
      "negative price" => ->(invoice) { invoice.line_items.first.price.amount = -1 },
      "invoicing period" => ->(invoice) { invoice.delivery = Model::Delivery.new(invoicing_period: Model::InvoicingPeriod.new(start_date: "2024-02-01", end_date: "2024-01-01")) },
      "line period" => lambda { |invoice|
        invoice.line_items.first.period_start_date = "2024-02-01"
        invoice.line_items.first.period_end_date = "2024-01-01"
      },
      "seller identification" => lambda { |invoice|
        invoice.seller.vat_identifier = nil
        invoice.seller.legal_registration_id = nil
        invoice.seller.identifiers = []
      }
    )
  end

  # Each category with rates that fit and that do not, at a line, an
  # allowance and a charge, and with and without an exemption reason
  def test_finds_the_vat_rules_the_schematron_finds
    changes = Rules::VatCategory::ALL.product([nil, 0, 7, -1], [nil, "Reason"]).to_h do |category, rate, reason|
      ["#{category.code} at #{rate.inspect}, reason #{reason.inspect}", lambda { |invoice|
        invoice.line_items.first.item.tax_category = category.code
        invoice.line_items.first.item.tax_percent = rate
        [false, true].each { |charge| invoice.allowance_charges << allowance_charge(charge, tax_category_code: category.code, tax_percent: rate) }
        subtotal = invoice.tax_breakdown.subtotals.first
        subtotal.category_code = category.code
        subtotal.exemption_reason = reason
      }]
    end

    assert_same_rules(changes)
  end

  XRECHNUNG_RULE_SETS = {
    Zugpferd::SyntaxBinding::UBL_2_1 => %i[cen_ubl xrechnung_ubl],
    Zugpferd::SyntaxBinding::CII_D16B => %i[cen_cii xrechnung_cii]
  }.freeze

  # Each wrong code, the codes only the extension or CVD takes, and the rules
  # of Peppol: the same rules at the same level as KoSIT's validator, for each
  # specification it has a scenario for
  def test_finds_the_levels_kosit_gives
    skip "run bin/setup-schemas" unless File.exist?(scenarios_path)

    changes = code_mutations.merge(
      "XR01" => ->(invoice) { invoice.buyer.identifier = Model::Identifier.new(value: "1", scheme: "XR01") },
      "XR01 as electronic address" => ->(invoice) { invoice.buyer.electronic_address.scheme = "XR01" },
      "XML attachment" => ->(invoice) { invoice.additional_documents << attachment("application/xml") },
      "CVD" => ->(invoice) { invoice.line_items.first.item.classifications << Model::Identifier.new(value: "1", scheme: "CVD") },
      "R120 kept" => ->(invoice) { invoice.line_items.first.line_extension_amount = line_net(invoice) + BigDecimal("0.02") },
      "R120 broken" => ->(invoice) { invoice.line_items.first.line_extension_amount = line_net(invoice) + BigDecimal("0.03") },
      "R120 broken in HUF" => lambda { |invoice|
        invoice.currency_code = "HUF"
        invoice.line_items.first.line_extension_amount = line_net(invoice) + BigDecimal("0.51")
      },
      "R110 kept" => ->(invoice) { set_periods(invoice, "2024-02-01") },
      "R110 broken" => ->(invoice) { set_periods(invoice, "2024-01-31") }
    )
    specifications = [Zugpferd::Specification::XRECHNUNG_3_0, Zugpferd::Specification::XRECHNUNG_3_0_EXTENSION, Zugpferd::Specification::XRECHNUNG_3_0_CVD]
    differences = changes.to_a.product(specifications).flat_map do |(label, change), specification|
      invoice = build_sample_invoice
      invoice.customization_id = specification.identifier
      change.call(invoice)
      document = Zugpferd::Conversion::DocumentAdapter.document(invoice)
      XRECHNUNG_RULE_SETS.filter_map do |syntax, rule_sets|
        expected = kosit_errors(syntax.serializer.serialize(document), rule_sets, specification) - FOLLOW_UPS.fetch(label, []).map { |id| [id, "fatal"] }
        found = Rules.check(document, syntax).map { |finding| [finding.rule.ids.first, finding.level.to_s] }.uniq.sort

        "#{label}, #{specification} in #{syntax}: KoSIT #{expected}, Rules #{found}" if expected != found
      end
    end

    assert_empty differences
  end

  def test_finds_nothing_else_in_the_test_suite
    skip "run bin/setup-schemas" unless testsuite_available?

    differences = Dir[File.join(testsuite_path, "src/test/{business-cases,technical-cases}/*/*.xml")].sort.filter_map do |path|
      xml = File.read(path)
      reading = Zugpferd::Reader.read(xml)
      expected = known_errors(xml, RULE_SETS.fetch(reading.syntax))
      found = found_rules(reading.to_document, reading.syntax)

      "#{File.basename(path)}: Schematron #{expected}, Rules #{found}" if (found - expected).any?
    end

    assert_empty differences
  end

  private

  def scenarios_path
    File.join(SCHEMAS_PATH, "kosit/scenarios.xml")
  end

  # The errors of the Schematrons at the level KoSIT gives them, read from
  # its scenarios here again and not through the generator
  def kosit_errors(xml, rule_sets, specification)
    @scenarios ||= Nokogiri::XML(File.read(scenarios_path)).remove_namespaces!.xpath("//scenario")
    scenario = @scenarios.find { |entry| entry.at_xpath("match").text.include?("'#{specification.identifier}'") }
    levels = scenario.xpath(".//customLevel").to_h { |level| [level.text.strip, level["level"]] }
    known = KNOWN + PEPPOL.flat_map(&:ids) + Rules::RuleSet::XRECHNUNG_3_0_EXTENSION.additional_code_lists.values.map(&:id) +
      Rules::RuleSet::XRECHNUNG_3_0_CVD.additional_code_lists.values.map(&:id)

    schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |error| known.include?(error.id) }
      .map { |error| [error.id, levels.fetch(error.id, error.flag)] }.uniq.sort
  end

  def line_net(invoice)
    line = invoice.line_items.first
    line.invoiced_quantity * line.price.amount
  end

  def set_periods(invoice, line_start)
    invoice.delivery = Model::Delivery.new(invoicing_period: Model::InvoicingPeriod.new(start_date: "2024-02-01", end_date: "2024-02-29"))
    invoice.line_items.first.period_start_date = line_start
  end

  def assert_same_rules(changes)
    differences = changes.flat_map do |label, change|
      invoice = build_sample_invoice
      change.call(invoice)
      document = Zugpferd::Conversion::DocumentAdapter.document(invoice)
      RULE_SETS.filter_map do |syntax, rule_set|
        expected = known_errors(syntax.serializer.serialize(document), rule_set) - FOLLOW_UPS.fetch(label, [])
        found = found_rules(document, syntax)

        "#{label} in #{syntax}: Schematron #{expected}, Rules #{found}" if expected != found
      end
    end

    assert_empty differences
  end

  def known_errors(xml, rule_set)
    schematron_validator.validate(xml, rule_set: rule_set).map(&:id).uniq.sort & KNOWN
  end

  def found_rules(document, syntax)
    Rules.check(document, syntax).flat_map { |finding| finding.rule.ids }.uniq.sort & KNOWN
  end
end
