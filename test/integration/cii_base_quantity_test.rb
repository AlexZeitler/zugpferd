require "test_helper"

# The KoSIT test suite puts the item price base quantity (BT-149, BT-150) of
# a CII invoice at the net price, at the gross price or at both
class CIIBaseQuantityTest < Minitest::Test
  include ValidatorHelper

  def setup
    skip "Testsuite nicht vorhanden" unless testsuite_available?
  end

  def test_reads_base_quantity_at_net_price_only
    price = price_of("03.05a", 0)

    assert_equal BigDecimal("366"), price.base_quantity
    assert_equal "DAY", price.base_quantity_unit_code
  end

  def test_reads_base_quantity_at_both_prices
    price = price_of("01.20a", 0)

    assert_equal BigDecimal("1"), price.base_quantity
    assert_equal "C62", price.base_quantity_unit_code
  end

  def test_reads_base_quantity_at_gross_price_only
    price = price_of("03.07a", 0)

    assert_equal BigDecimal("1"), price.base_quantity
    assert_equal "XPP", price.base_quantity_unit_code
  end

  def test_reads_no_base_quantity_when_neither_price_has_one
    price = price_of("03.07a", 1)

    assert_nil price.base_quantity
    assert_nil price.base_quantity_unit_code
  end

  private

  def price_of(business_case, line_index)
    path = File.join(testsuite_path,
      "src/test/business-cases/standard/#{business_case}-INVOICE_uncefact.xml")
    Zugpferd::CII::Reader.new.read(File.read(path)).line_items.fetch(line_index).price
  end
end
