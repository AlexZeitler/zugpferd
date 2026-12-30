require "test_helper"

class CodeListTest < Minitest::Test
  CodeList = Zugpferd::Rules::CodeList
  UBL = Zugpferd::SyntaxBinding::UBL_2_1
  CII = Zugpferd::SyntaxBinding::CII_D16B

  # Each list the generator writes has its constant, and none is left over
  def test_covers_every_generated_code_list
    assert_equal Zugpferd::UBL::CodeLists::CODES.keys, CodeList::ALL.map(&:id)
    assert_equal Zugpferd::CII::CodeLists::CODES.keys, CodeList::ALL.map(&:id)
  end

  def test_is_a_closed_set
    assert_raises(NoMethodError) { CodeList.new(id: "BR-CL-99") }
    assert_raises(NoMethodError) { CodeList[id: "BR-CL-99"] }
    assert_raises(NoMethodError) { CodeList::UNIT.with(id: "BR-CL-99") }
  end

  # UBL states BT-8 in UNTDID 2005, CII in UNTDID 2475
  def test_the_codes_depend_on_the_syntax
    assert CodeList::TAX_POINT_DATE.include?("35", UBL)
    refute CodeList::TAX_POINT_DATE.include?("35", CII)
    assert CodeList::TAX_POINT_DATE.include?("29", CII)
  end

  def test_reads_a_code_as_the_schematron_does
    assert CodeList::UNIT.include?(" C62 ", UBL)
    refute CodeList::UNIT.include?("Stk", UBL)
    refute CodeList::MIME.include?(" application/pdf ", UBL)
    assert CodeList::VAT_EXEMPTION_REASON.include?("vatex-eu-ic", UBL)
  end
end
