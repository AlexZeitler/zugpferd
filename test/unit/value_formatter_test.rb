require "test_helper"
require "zugpferd/value_formatter"

class ValueFormatterTest < Minitest::Test
  include Zugpferd::ValueFormatter

  def test_writes_a_big_decimal_in_plain_notation_without_trailing_zeros
    {
      "100.50" => "100.5", "100.00" => "100", "1000" => "1000", "0" => "0",
      "-0.10" => "-0.1", "1e-5" => "0.00001", "1e20" => "100000000000000000000",
    }.each do |value, text|
      assert_equal text, format_decimal(BigDecimal(value))
    end
  end

  def test_writes_a_float_in_plain_notation
    { 19.0 => "19", 0.5 => "0.5", -2.25 => "-2.25", 1.0e-05 => "0.00001", 1.0e20 => "100000000000000000000" }.each do |value, text|
      assert_equal text, format_decimal(value)
    end
  end

  def test_writes_other_values_as_they_are
    assert_equal "19", format_decimal(19)
    assert_equal "19.00", format_decimal("19.00")
  end

  # For the JSON of the models; the writers keep it private
  def test_format_decimal_is_a_method_of_the_module_as_well
    assert_equal "100.5", Zugpferd::ValueFormatter.format_decimal(BigDecimal("100.50"))
    refute_respond_to Zugpferd::UBL::Writer.new, :format_decimal
    refute_respond_to Zugpferd::CII::Writer.new, :format_decimal
  end

  def test_raises_for_a_value_that_is_no_number
    [Float::NAN, Float::INFINITY, -Float::INFINITY, BigDecimal("NaN"), BigDecimal("Infinity")].each do |value|
      assert_raises(ArgumentError) { format_decimal(value) }
    end
  end
end
