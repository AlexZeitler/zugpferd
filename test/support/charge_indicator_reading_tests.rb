# Tests on how a reader converts the charge indicator of document level
# allowances and charges, shared by the UBL and CII reader tests. The
# including test defines
#
# - +CHARGE_INDICATOR_PATH+: XPath of the indicator of the charge in the XML
#   that the writer produces for +invoice_with_every_decimal+, which holds an
#   allowance followed by a charge
# - +read_charge_indicator_with(value)+: writes that invoice, sets that
#   indicator to +value+ and reads the result
# - +read_without_charge_indicator+: writes that invoice, removes that
#   indicator and reads the result
#
# The including test also includes +DecimalReadingTests+.
module ChargeIndicatorReadingTests
  TERM = "BG-20/BG-21"

  def test_reads_every_notation_of_true_as_charge
    ["true", "1", " true\n", "\t1 "].each do |value|
      charges = read_charge_indicator_with(value).allowance_charges.map(&:charge_indicator)

      assert_equal [false, true], charges, "#{value.inspect} was misread"
    end
  end

  def test_reads_every_notation_of_false_as_allowance
    ["false", "0", " false ", "\r\n0"].each do |value|
      charges = read_charge_indicator_with(value).allowance_charges.map(&:charge_indicator)

      assert_equal [false, false], charges, "#{value.inspect} was misread"
    end
  end

  def test_rejects_charge_indicators_outside_xsd_boolean
    ["TRUE", "True", "yes", "2", "-1", "", "true false", "10", "\u0661"].each do |value|
      error = assert_raises(Zugpferd::InvalidValueError, "#{value.inspect} was read") do
        read_charge_indicator_with(value)
      end
      assert_equal TERM, error.business_term
      assert_equal value, error.value
    end
  end

  def test_rejects_child_elements_in_the_charge_indicator
    error = assert_raises(Zugpferd::InvalidValueError) do
      read_with_child_element(invoice_with_every_decimal, self.class::CHARGE_INDICATOR_PATH)
    end

    assert_equal TERM, error.business_term
  end

  def test_raises_for_a_missing_charge_indicator
    error = assert_raises(Zugpferd::MissingValueError) { read_without_charge_indicator }

    assert_equal TERM, error.business_term
  end
end
