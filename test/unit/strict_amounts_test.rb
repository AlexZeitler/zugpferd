require "test_helper"

# Writers with strict: true raise for an amount with more than two decimals
# (BR-DEC-01 to BR-DEC-28) instead of writing it.
class StrictAmountsTest < Minitest::Test
  include Zugpferd::Model

  WRITERS = [Zugpferd::UBL::Writer, Zugpferd::CII::Writer].freeze

  def test_raises_for_an_amount_with_more_than_two_decimals
    invoice = invoice_with(line_extension_amount: "10.005")

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::InvalidValueError) { writer.new(strict: true).write(invoice) }

      assert_equal "BT-131", error.business_term
      assert_equal "10.005", error.value
    end
  end

  def test_names_the_business_term_of_each_amount
    {
      "BT-106" => ->(i) { i.monetary_totals.line_extension_amount = BigDecimal("10.005") },
      "BT-107" => ->(i) { i.monetary_totals.allowance_total_amount = BigDecimal("10.005") },
      "BT-108" => ->(i) { i.monetary_totals.charge_total_amount = BigDecimal("10.005") },
      "BT-109" => ->(i) { i.monetary_totals.tax_exclusive_amount = BigDecimal("10.005") },
      "BT-110" => ->(i) { i.tax_breakdown.tax_amount = BigDecimal("1.905") },
      "BT-112" => ->(i) { i.monetary_totals.tax_inclusive_amount = BigDecimal("10.005") },
      "BT-113" => ->(i) { i.monetary_totals.prepaid_amount = 10.005 },
      "BT-114" => ->(i) { i.monetary_totals.payable_rounding_amount = "0.005" },
      "BT-115" => ->(i) { i.monetary_totals.payable_amount = BigDecimal("10.005") },
      "BT-116" => ->(i) { i.tax_breakdown.subtotals.first.taxable_amount = BigDecimal("10.005") },
      "BT-117" => ->(i) { i.tax_breakdown.subtotals.first.tax_amount = BigDecimal("1.905") },
      "BT-92" => ->(i) { i.allowance_charges << AllowanceCharge.new(charge_indicator: false, amount: "1.005") },
      "BT-93" => ->(i) { i.allowance_charges << AllowanceCharge.new(charge_indicator: false, amount: 1, base_amount: 10.005) },
      "BT-99" => ->(i) { i.allowance_charges << AllowanceCharge.new(charge_indicator: true, amount: "1.005") },
      "BT-100" => ->(i) { i.allowance_charges << AllowanceCharge.new(charge_indicator: true, amount: 1, base_amount: 10.005) },
    }.each do |business_term, change|
      WRITERS.each do |writer|
        invoice = invoice_with
        change.call(invoice)
        error = assert_raises(Zugpferd::InvalidValueError, business_term) { writer.new(strict: true).write(invoice) }

        assert_equal business_term, error.business_term
      end
    end
  end

  def test_raises_for_the_vat_amount_in_the_tax_currency
    invoice = invoice_with
    invoice.tax_currency_code = "GBP"
    invoice.tax_breakdown.tax_amount_in_tax_currency = BigDecimal("1.605")

    WRITERS.each do |writer|
      error = assert_raises(Zugpferd::InvalidValueError) { writer.new(strict: true).write(invoice) }

      assert_equal "BT-111", error.business_term
    end
  end

  def test_writes_amounts_of_at_most_two_decimals
    invoice = invoice_with(line_extension_amount: 10.5)

    WRITERS.each do |writer|
      assert_includes writer.new(strict: true).write(invoice), ">10.5<"
    end
  end

  # Every amount of the models. The models do not say which of their
  # decimals is an amount, so a new one belongs here
  AMOUNTS = {
    LineItem => %i[line_extension_amount],
    MonetaryTotals => %i[
      line_extension_amount tax_exclusive_amount tax_inclusive_amount payable_amount
      prepaid_amount payable_rounding_amount allowance_total_amount charge_total_amount
    ],
    TaxBreakdown => %i[tax_amount tax_amount_in_tax_currency],
    TaxSubtotal => %i[taxable_amount tax_amount],
    AllowanceCharge => %i[amount base_amount],
  }.freeze

  def test_checks_every_amount_of_the_models
    invoice = invoice_with
    invoice.tax_currency_code = "GBP"
    invoice.allowance_charges << AllowanceCharge.new(charge_indicator: false, amount: 1)
    amounts = [invoice.line_items.first, invoice.monetary_totals, invoice.tax_breakdown,
               invoice.tax_breakdown.subtotals.first, invoice.allowance_charges.first].flat_map do |model|
      AMOUNTS.fetch(model.class).map { |attribute| [model, attribute] }
    end

    assert_equal 15, amounts.size
    amounts.each do |model, attribute|
      before = model.public_send(attribute)
      model.public_send(:"#{attribute}=", "10.005")

      WRITERS.each do |writer|
        assert_raises(Zugpferd::InvalidValueError, "#{model.class}##{attribute}") { writer.new(strict: true).write(invoice) }
      end
      model.public_send(:"#{attribute}=", before || 1)
    end
  end

  def test_leaves_prices_quantities_and_percentages_alone
    invoice = invoice_with
    line = invoice.line_items.first
    line.invoiced_quantity = BigDecimal("1.2345")
    line.price = Price.new(amount: "8.10125", base_quantity: BigDecimal("0.125"))
    line.item = Item.new(name: "Strom", tax_category: "S", tax_percent: BigDecimal("19.125"))

    WRITERS.each do |writer|
      assert_includes writer.new(strict: true).write(invoice), ">8.10125<"
    end
  end

  def test_writes_any_amount_by_default
    invoice = invoice_with(line_extension_amount: "10.005")

    WRITERS.each do |writer|
      assert_includes writer.new.write(invoice), ">10.005<"
    end
  end

  private

  def invoice_with(line_extension_amount: 10)
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))
    invoice.line_items << LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62",
                                       line_extension_amount: line_extension_amount)
    invoice.tax_breakdown = TaxBreakdown.new(tax_amount: "1.9", currency_code: "EUR")
    invoice.tax_breakdown.subtotals << TaxSubtotal.new(taxable_amount: 10, tax_amount: "1.9", category_code: "S",
                                                       currency_code: "EUR", percent: 19)
    invoice.monetary_totals = MonetaryTotals.new(line_extension_amount: 10, tax_exclusive_amount: 10,
                                                 tax_inclusive_amount: "11.9", payable_amount: "11.9")
    invoice
  end
end
