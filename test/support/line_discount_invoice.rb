# The worked example of the tests on line allowances (BG-27) and charges
# (BG-28): 10 pieces at 100.00 with 10 % off, line total 900.00. The other
# amounts follow by hand: VAT 19 % of 900.00 is 171.00, the total 1071.00.
#
# The including test also includes +SampleInvoice+.
module LineDiscountInvoice
  # @param doc [Zugpferd::Model::BillingDocument] a sample document
  def with_line_discount(doc)
    line = set_line(doc, "900.00", "171.00", "1071.00")
    line.allowance_charges << ten_percent_off
    doc
  end

  # 1000.00 - 100.00 + 25.00 is 925.00; VAT 175.75, total 1100.75
  def with_line_discount_and_charge(doc)
    line = set_line(doc, "925.00", "175.75", "1100.75")
    line.allowance_charges << ten_percent_off
    line.allowance_charges << Zugpferd::Model::LineAllowanceCharge.new(
      charge_indicator: true, amount: "25.00", base_amount: "1000.00",
      multiplier_factor: "2.5", reason_code: "ABL", reason: "Packaging"
    )
    doc
  end

  def ten_percent_off
    Zugpferd::Model::LineAllowanceCharge.new(
      charge_indicator: false, amount: "100.00", base_amount: "1000.00",
      multiplier_factor: "10", reason_code: "95", reason: "Discount"
    )
  end

  private

  def set_line(doc, net, vat, gross)
    line = doc.line_items.first
    line.invoiced_quantity = "10"
    line.line_extension_amount = net
    doc.tax_breakdown.tax_amount = vat
    doc.tax_breakdown.subtotals.first.taxable_amount = net
    doc.tax_breakdown.subtotals.first.tax_amount = vat
    doc.monetary_totals = Zugpferd::Model::MonetaryTotals.new(
      line_extension_amount: net, tax_exclusive_amount: net,
      tax_inclusive_amount: gross, payable_amount: gross
    )
    line
  end
end
