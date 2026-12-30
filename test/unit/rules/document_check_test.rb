require "test_helper"

# Rules.check finds what the writers found with strict: true, now that the
# serializers check nothing: the same values and business terms, as often as they are written, for each code
# change of CodeMutations, unrounded amounts and the documents of the
# XRechnung test suite, in UBL and in CII.
class DocumentCheckTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include CodeMutations

  WRITERS = {Zugpferd::SyntaxBinding::UBL_2_1 => Zugpferd::UBL::Writer, Zugpferd::SyntaxBinding::CII_D16B => Zugpferd::CII::Writer}.freeze

  def test_finds_each_code_outside_its_list
    code_mutations.each do |business_term, change|
      invoice = build_sample_invoice
      change.call(invoice)

      assert_same_findings(invoice, business_term)
    end
  end

  def test_finds_unrounded_amounts
    invoice = build_sample_invoice
    invoice.monetary_totals.payable_amount = BigDecimal("10.005")
    invoice.line_items.first.line_extension_amount = BigDecimal("1.001")
    invoice.tax_breakdown.subtotals.first.tax_amount = BigDecimal("0.333")
    invoice.allowance_charges << allowance_charge(true, amount: BigDecimal("1.234"), base_amount: BigDecimal("2.345"))

    assert_same_findings(invoice, "amounts")
  end

  # Once per payment means element, as the serializers write one per credit transfer
  def test_finds_a_code_as_often_as_it_is_written
    invoice = build_sample_invoice
    invoice.payment_instructions.payment_means_code = "SEPA"
    invoice.payment_instructions.credit_transfers << Zugpferd::Model::CreditTransfer.new(account_id: "DE02100100109307118603")

    assert_same_findings(invoice, "two credit transfers")
    assert_equal 2, check(invoice, Zugpferd::SyntaxBinding::UBL_2_1).count { |finding| finding.business_term == "BT-81" }
  end

  def test_finds_what_the_strict_writers_found_in_the_test_suite
    skip "run bin/setup-schemas" unless testsuite_available?

    Dir[File.join(testsuite_path, "src/test/{business-cases/standard,business-cases/extension,technical-cases/cius,technical-cases/cvd}/*.xml")].sort.each do |fixture|
      reader = fixture.end_with?("_ubl.xml") ? Zugpferd::UBL::Reader : Zugpferd::CII::Reader
      assert_same_findings(reader.new.read(File.read(fixture)), File.basename(fixture))
    end
  end

  private

  # The strict writers know the amounts and the code lists only
  def check(model, syntax)
    Zugpferd::Rules.check(Zugpferd::Conversion::DocumentAdapter.document(model), syntax).select { |finding| finding.rule.ids.first&.match?(/\ABR-(CL|DEC)-/) }
  end

  def assert_same_findings(model, label)
    WRITERS.each do |syntax, writer|
      strict = begin
        writer.new(strict: true).write(model)
        []
      rescue Zugpferd::StrictError => error
        error.findings
      rescue Zugpferd::UnwritableValueError
        next
      end

      assert_equal comparable(strict), comparable(check(model, syntax)), "#{label} in #{syntax}"
    end
  end

  def comparable(findings)
    findings.map { |finding| [finding.business_term, finding.value] }.sort
  end
end
