require "test_helper"

# Validates lines with allowances (BG-27) and charges (BG-28) against the
# XSD, the CEN EN 16931 and the XRechnung Schematron, and reads official
# invoices that have some.
class LineAllowanceChargesIntegrationTest < Minitest::Test
  include SampleInvoice
  include LineDiscountInvoice
  include ModelComparison
  include ValidatorHelper

  SYNTAXES = {
    ubl_invoice: [Zugpferd::UBL::Writer, :build_sample_invoice, %i[cen_ubl xrechnung_ubl]],
    ubl_credit_note: [Zugpferd::UBL::Writer, :build_sample_credit_note, %i[cen_ubl xrechnung_ubl]],
    cii: [Zugpferd::CII::Writer, :build_sample_invoice, %i[cen_cii xrechnung_cii]],
  }.freeze

  SYNTAXES.each do |schema_key, (writer, sample, rule_sets)|
    define_method("test_#{schema_key}_with_a_line_discount_is_valid") do
      assert_valid(writer.new.write(with_line_discount(send(sample))), schema_key:, rule_sets:)
    end

    define_method("test_#{schema_key}_with_a_line_discount_and_a_line_charge_is_valid") do
      assert_valid(writer.new.write(with_line_discount_and_charge(send(sample))), schema_key:, rule_sets:)
    end
  end

  # From the CEN rules. The line of example5 also has a discount of 1.00 in its
  # price (BT-147), which is no allowance of the line
  CEN_EXAMPLES = {
    "ubl/examples/ubl-tc434-example5.xml" => [Zugpferd::UBL::Reader, Zugpferd::UBL::Writer, [
      [false, "100", "1000", "10", "100", "Loyal customer"],
      [true, "100", "1000", "10", "ABL", "Packaging"],
    ]],
    "cii/examples/XRechnung-O.xml" => [Zugpferd::CII::Reader, Zugpferd::CII::Writer, [
      [true, "15894.27", "83654.15", "19", "ZZZ", "Versicherungssteuer"],
      [true, "33349.38", "252646.80", "22", "ZZZ", "Versicherungssteuer"],
    ]],
  }.freeze

  CEN_EXAMPLES.each do |file, (reader, writer, expected)|
    define_method("test_reads_#{File.basename(file, ".xml").tr("-", "_")}") do
      assert_reads File.join(schemas_path, "schematron/cen", file), reader, writer, expected
    end
  end

  # The same invoice in both syntaxes, from the XRechnung test suite
  { "ubl" => [Zugpferd::UBL::Reader, Zugpferd::UBL::Writer],
    "uncefact" => [Zugpferd::CII::Reader, Zugpferd::CII::Writer] }.each do |syntax, (reader, writer)|
    define_method("test_reads_xrechnung_03_07a_#{syntax}") do
      assert_reads File.join(testsuite_path, "src/test/business-cases/standard/03.07a-INVOICE_#{syntax}.xml"), reader, writer, [
        [true, "20000", "200000", "10", "TAC", "Testing"],
        [true, "20000", "200000", "10", "TAC", "Testing 2"],
        [false, "20000", "200000", "10", "102", "Fixed long term"],
        [false, "20000", "200000", "10", "102", "Fixed long term 2"],
      ]
    end
  end

  private

  def assert_reads(path, reader, writer, expected)
    skip "#{File.basename(path)} not available" unless File.exist?(path)

    doc = reader.new.read(File.read(path))
    entries = doc.line_items.flat_map(&:allowance_charges)

    assert_equal expected.map { |charge, amount, base, percent, code, reason|
      [charge, BigDecimal(amount), BigDecimal(base), BigDecimal(percent), code, reason]
    }, entries.map { |e| [e.charge_indicator, e.amount, e.base_amount, e.multiplier_factor, e.reason_code, e.reason] }
    assert_same_model doc.line_items, reader.new.read(writer.new.write(doc)).line_items
  end

  def assert_valid(xml, schema_key:, rule_sets:)
    schema_errors = schema_validator.validate(xml, schema_key:)
    assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"

    errors = schematron_validator.validate_all(xml, rule_sets:)
    fatal = errors.select { |e| e.flag == "fatal" }
    assert_empty fatal, "Fatal Schematron errors:\n#{fatal.map { |e| "[#{e.id}] #{e.text}" }.join("\n")}"
  end
end
