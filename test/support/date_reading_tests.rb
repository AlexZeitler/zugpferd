# Tests on how a reader converts dates, shared by the UBL and CII reader
# tests. The including test defines
#
# - +DATE_PATHS+: business term => XPath of the date element in the XML that
#   the writer produces for {#invoice_with_every_date}
# - +read_date_with(business_term, value)+: writes that invoice, sets the
#   element of the business term to +value+ and reads the result
# - +VALID_DATES+: raw value => date it must be read as
# - +INVALID_DATES+: raw values that must be rejected
#
# The including test also includes +XmlHelper+, +SampleInvoice+ and
# +DecimalReadingTests+, whose +read_with_child_element+ it uses.
module DateReadingTests
  def test_reads_valid_dates
    self.class::VALID_DATES.each do |value, expected|
      assert_equal expected, read_date_with("BT-2", value).issue_date, "#{value.inspect} was misread"
    end
  end

  def test_reads_dates_in_the_gregorian_calendar
    date = read_date_with("BT-2", self.class::VALID_DATES.keys.first).issue_date

    assert_predicate date, :gregorian?
    assert_equal Date::GREGORIAN, date.start
  end

  def test_rejects_invalid_dates
    self.class::INVALID_DATES.each do |value|
      error = assert_raises(Zugpferd::InvalidValueError, "#{value.inspect} was read") do
        read_date_with("BT-2", value)
      end
      assert_equal "BT-2", error.business_term
      assert_equal value, error.value
    end
  end

  def test_checks_every_date
    self.class::DATE_PATHS.each_key do |business_term|
      error = assert_raises(Zugpferd::InvalidValueError, "#{business_term} was read") do
        read_date_with(business_term, "10")
      end
      assert_equal business_term, error.business_term
    end
  end

  def test_rejects_child_elements_in_every_date
    self.class::DATE_PATHS.each do |business_term, xpath|
      error = assert_raises(Zugpferd::InvalidValueError, "#{business_term} was read") do
        read_with_child_element(invoice_with_every_date, xpath)
      end
      assert_equal business_term, error.business_term
      assert_includes error.message, "child elements"
    end
  end

  def test_reads_every_date
    doc = read_date_with("BT-2", self.class::VALID_DATES.keys.first)

    assert_equal Date.new(2024, 1, 25), doc.due_date
    assert_equal Date.new(2024, 1, 10), doc.delivery.actual_delivery_date
    assert_equal Date.new(2024, 1, 1), doc.delivery.invoicing_period.start_date
    assert_equal Date.new(2024, 1, 31), doc.delivery.invoicing_period.end_date
    assert_equal Date.new(2023, 12, 15), doc.preceding_invoices.first.issue_date
    assert_equal Date.new(2024, 1, 2), doc.line_items.first.period_start_date
    assert_equal Date.new(2024, 1, 30), doc.line_items.first.period_end_date
  end

  private

  # The sample invoice plus every optional date the readers know
  def invoice_with_every_date
    invoice = build_sample_invoice
    invoice.delivery = Zugpferd::Model::Delivery.new(
      actual_delivery_date: Date.new(2024, 1, 10),
      invoicing_period: Zugpferd::Model::InvoicingPeriod.new(start_date: Date.new(2024, 1, 1), end_date: Date.new(2024, 1, 31))
    )
    invoice.preceding_invoices << Zugpferd::Model::PrecedingInvoice.new(
      number: "RE-0815", issue_date: Date.new(2023, 12, 15)
    )
    line = invoice.line_items.first
    line.period_start_date = Date.new(2024, 1, 2)
    line.period_end_date = Date.new(2024, 1, 30)
    invoice
  end
end
