require "test_helper"

# Rules.check against the CEN Schematron, for each code outside its list and
# an amount with three decimals: what it finds, the Schematron rejects by
# the same rule, and the Schematron has no other code list or decimal rule
# it does not find, but for FOLLOW_UPS.
class RulesIntegrationTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include CodeMutations

  RULE_SETS = {
    Zugpferd::SyntaxBinding::UBL_2_1 => :cen_ubl,
    Zugpferd::SyntaxBinding::CII_D16B => :cen_cii
  }.freeze

  # Rules the Schematron reports on top, for the same mistake: the invoice
  # currency (BT-5) is also the currency of every amount, and BR-DEC-15 looks
  # for BT-111 in the VAT accounting currency (BT-6)
  FOLLOW_UPS = {"BT-5" => %w[BR-CL-03], "BT-6" => %w[BR-DEC-15]}.freeze

  def test_finds_the_rules_the_schematron_finds
    changes = code_mutations.merge("BT-131" => ->(invoice) { invoice.line_items.first.line_extension_amount = "10.005" })
    differences = changes.flat_map do |business_term, change|
      invoice = build_sample_invoice
      change.call(invoice)
      document = Zugpferd::Conversion::DocumentAdapter.document(invoice)
      RULE_SETS.filter_map do |syntax, rule_set|
        errors = schematron_validator.validate(syntax.serializer.serialize(document), rule_set: rule_set)
        expected = errors.map(&:id).grep(/\ABR-(CL|DEC)-/).uniq.sort - FOLLOW_UPS.fetch(business_term, [])
        found = Zugpferd::Rules.check(document, syntax).map { |finding| finding.rule.id }.uniq.sort

        "#{business_term} in #{syntax}: Schematron #{expected}, Rules #{found}" if expected != found
      end
    end

    assert_empty differences
  end
end
