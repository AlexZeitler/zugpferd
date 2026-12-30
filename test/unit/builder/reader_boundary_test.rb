require "test_helper"

# The rules of Zugpferd::Builder apply to what is issued, not to what is
# read. A document from someone else may break them, and a reader must still
# return it as it is, so that it can be shown and rejected. Each value here
# breaks a rule that Builder refuses; the readers return it unchanged.
class BuilderReaderBoundaryTest < Minitest::Test
  include SampleInvoice

  Builder = Zugpferd::Builder

  READERS = {
    Zugpferd::SyntaxBinding::UBL_2_1 => [Zugpferd::UBL::Writer, Zugpferd::UBL::Reader],
    Zugpferd::SyntaxBinding::CII_D16B => [Zugpferd::CII::Writer, Zugpferd::CII::Reader]
  }.freeze

  READERS.each do |syntax, (writer, reader)|
    define_method("test_#{syntax.name.downcase}_reader_returns_what_outgoing_refuses") do
      doc = reader.new.read(writer.new.write(invoice_against_the_rules))
      line = doc.line_items.first
      subtotal = doc.tax_breakdown.subtotals.first

      assert_equal BigDecimal("10.005"), line.line_extension_amount
      assert_equal BigDecimal("-5"), line.price.amount
      assert_equal ["S", BigDecimal(0)], [line.item.tax_category, line.item.tax_percent]
      assert_equal [Date.new(2024, 6, 30), Date.new(2024, 6, 1)], [line.period_start_date, line.period_end_date]
      assert_equal ["E", nil, nil], [subtotal.category_code, subtotal.exemption_reason, subtotal.exemption_reason_code]
      assert_equal BigDecimal("999.99"), doc.monetary_totals.payable_amount
    end
  end

  def test_ubl_reader_returns_a_vat_breakdown_in_another_currency
    invoice = invoice_against_the_rules
    invoice.tax_breakdown.subtotals.first.currency_code = "USD"
    doc = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(invoice))

    assert_equal "EUR", doc.currency_code
    assert_equal %w[USD], doc.tax_breakdown.subtotals.map(&:currency_code)
  end

  def test_outgoing_refuses_each_of_these_values
    {
      "BR-DEC-23" => -> { Builder::Amount.coerce(Zugpferd::Rules::AmountRule::LINE_NET, "10.005") },
      "BR-27" => -> { Builder::UnitPrice.coerce("BT-146", "-5") },
      "BR-S-05" => -> { Builder::VatCategory.new(code: "S", rate: 0) },
      "BR-30" => -> { Builder::InvoiceLinePeriod.new(start_date: Date.new(2024, 6, 30), end_date: Date.new(2024, 6, 1)) },
      "BR-E-10" => -> { Builder::VatCategory.new(code: "E", rate: 0) }
    }.each do |rule, attempt|
      error = assert_raises(Zugpferd::BusinessRuleError) { attempt.call }

      assert_includes error.rules, rule
    end
  end

  private

  # A line net amount with three decimals, a negative price, S at 0 %, a line
  # period that ends before it starts, E without an exemption reason, and an
  # amount due that follows from nothing
  def invoice_against_the_rules
    invoice = build_sample_invoice
    line = invoice.line_items.first
    line.line_extension_amount = "10.005"
    line.price.amount = "-5"
    line.item.tax_percent = "0"
    line.period_start_date = Date.new(2024, 6, 30)
    line.period_end_date = Date.new(2024, 6, 1)
    subtotal = invoice.tax_breakdown.subtotals.first
    subtotal.category_code = "E"
    subtotal.percent = "0"
    invoice.monetary_totals.payable_amount = "999.99"
    invoice
  end
end
