# Tests on how a reader converts decimals, shared by the UBL and CII reader
# tests. The including test defines
#
# - +DECIMAL_PATHS+: business term => XPath of the element in the XML that the
#   writer produces for {#invoice_with_every_decimal}. That invoice has a VAT
#   accounting currency (BT-6), so the XML holds two VAT totals: BT-110 in EUR
#   and BT-111 in GBP. An XPath to either must select it by its currency.
# - +read_with(business_term, value)+: writes that invoice, sets the element
#   of the business term to +value+ and reads the result
# - +REQUIRED_DECIMALS+: business terms EN 16931 requires
# - +read_without(business_term)+: writes that invoice, removes the element
#   of the business term and reads the result
# - +read_with_child_element(invoice, xpath)+: writes +invoice+, appends a
#   child element to the element at +xpath+ and reads the result
#
# The including test also includes +XmlHelper+ and +SampleInvoice+. Support
# files load in alphabetical order, so this module cannot include them itself.
module DecimalReadingTests
  # Outside the lexical space of xsd:decimal. Kernel#BigDecimal accepts most of them
  NOT_XSD_DECIMAL = [
    "1e3", "1E3", "1_000", "NaN", "Infinity", "-Infinity", "1e2000000000", "1e-2000000",
    "0x1A", "", " ", "1,5", "12.50 EUR", "+-1", "1.2.3", "١٢", "1 000"
  ].freeze

  def test_rejects_values_outside_xsd_decimal
    NOT_XSD_DECIMAL.each do |value|
      error = assert_raises(Zugpferd::InvalidValueError, "#{value.inspect} was read") do
        read_with("BT-115", value)
      end
      assert_equal "BT-115", error.business_term
      assert_equal value, error.value
    end
  end

  def test_reads_thirty_digits
    totals = read_with("BT-115", "1234567890123456789012345678.90").monetary_totals

    assert_equal BigDecimal("1234567890123456789012345678.9"), totals.payable_amount
  end

  def test_rejects_thirty_one_digits
    assert_raises(Zugpferd::InvalidValueError) { read_with("BT-115", "12345678901234567890123456789.01") }
  end

  def test_counts_leading_zeros_as_digits
    assert_raises(Zugpferd::InvalidValueError) { read_with("BT-115", "#{"0" * 30}1") }
  end

  def test_reads_sign_and_surrounding_whitespace
    assert_equal BigDecimal("12.5"), read_with("BT-115", " +12.50 ").monetary_totals.payable_amount
    assert_equal BigDecimal("-3"), read_with("BT-115", "\n\t-3\r\n").monetary_totals.payable_amount
  end

  def test_reads_short_forms_of_xsd_decimal
    assert_equal BigDecimal(1), read_with("BT-115", "1.").monetary_totals.payable_amount
    assert_equal BigDecimal("0.5"), read_with("BT-115", ".5").monetary_totals.payable_amount
    assert_equal BigDecimal("-0.5"), read_with("BT-115", "-.5").monetary_totals.payable_amount
  end

  def test_checks_every_decimal
    self.class::DECIMAL_PATHS.each_key do |business_term|
      error = assert_raises(Zugpferd::InvalidValueError, "#{business_term} was read") do
        read_with(business_term, "1e3")
      end
      assert_equal business_term, error.business_term
    end
  end

  def test_rejects_child_elements_in_every_decimal
    self.class::DECIMAL_PATHS.each do |business_term, xpath|
      error = assert_raises(Zugpferd::InvalidValueError, "#{business_term} was read") do
        read_with_child_element(invoice_with_every_decimal, xpath)
      end
      assert_equal business_term, error.business_term
      assert_includes error.message, "child elements"
    end
  end

  def test_error_message_names_term_and_shortens_value
    error = assert_raises(Zugpferd::InvalidValueError) { read_with("BT-115", "9" * 1_000_000) }

    assert_includes error.message, "BT-115"
    assert_operator error.message.length, :<, 200
  end

  # Whether a decimal has to be there is a business rule, e.g. BR-13, and
  # the readers check none: the elements that are there are read
  def test_reads_a_document_without_a_mandatory_decimal
    self.class::REQUIRED_DECIMALS.each do |business_term|
      assert_equal "EUR", read_without(business_term).currency_code, business_term
    end
    assert_nil read_without("BT-115").monetary_totals.payable_amount
    assert_nil read_without("BT-129").line_items.first.invoiced_quantity
    assert_nil read_without("BT-146").line_items.first.price.amount
  end

  def test_reads_missing_optional_decimals_as_nil
    assert_nil read_without("BT-113").monetary_totals.prepaid_amount
    assert_nil read_without("BT-149").line_items.first.price.base_quantity
    assert_nil read_without("BT-111").tax_breakdown.tax_amount_in_tax_currency
  end

  def test_invalid_value_error_is_a_zugpferd_error
    assert_operator Zugpferd::InvalidValueError, :<, Zugpferd::Error
  end

  private

  # The sample invoice plus every optional decimal the readers know. BT-6
  # differs from BT-5 (EUR), so BT-111 is written as a total of its own
  def invoice_with_every_decimal
    invoice = build_sample_invoice
    invoice.line_items.first.price.base_quantity = BigDecimal(1)
    invoice.tax_currency_code = "GBP"
    invoice.tax_breakdown.tax_amount_in_tax_currency = BigDecimal("16.50")

    totals = invoice.monetary_totals
    totals.allowance_total_amount = BigDecimal(10)
    totals.charge_total_amount = BigDecimal(5)
    totals.prepaid_amount = BigDecimal(1)
    totals.payable_rounding_amount = BigDecimal("0.01")

    invoice.allowance_charges << allowance_charge(false, "10.00", "Rabatt")
    invoice.allowance_charges << allowance_charge(true, "5.00", "Fracht")
    [false, true].each do |charge|
      invoice.line_items.first.allowance_charges << Zugpferd::Model::LineAllowanceCharge.new(
        charge_indicator: charge, amount: "10.00", base_amount: "100.00", multiplier_factor: "10"
      )
    end
    invoice
  end

  def allowance_charge(charge, amount, reason)
    Zugpferd::Model::AllowanceCharge.new(
      charge_indicator: charge, amount: amount, base_amount: "100.00",
      multiplier_factor: BigDecimal(10), reason: reason,
      tax_category_code: "S", tax_percent: BigDecimal(19)
    )
  end
end
