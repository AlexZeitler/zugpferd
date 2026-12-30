require "test_helper"

class CodeListTest < Minitest::Test
  CodeList = Zugpferd::Rules::CodeList
  UBL = Zugpferd::SyntaxBinding::UBL_2_1
  CII = Zugpferd::SyntaxBinding::CII_D16B

  def test_the_generated_file_matches_the_schematron
    load File.expand_path("../../../bin/generate-code-lists", __dir__)
    skip "the CEN Schematron is missing, run bin/setup-schemas" unless CodeListGenerator.sources?(SCHEMAS_PATH)

    assert_equal CodeListGenerator.file(SCHEMAS_PATH), File.read(File.expand_path("../../../#{CodeListGenerator::PATH}", __dir__)),
      "#{CodeListGenerator::PATH} is out of date, run bin/generate-code-lists"
  end

  def test_every_list_is_frozen_and_has_codes
    CodeList::ALL.each do |list|
      Zugpferd::SyntaxBinding::ALL.each { |syntax| assert list.codes(syntax).frozen? && list.codes(syntax).any?, list.id }
    end
  end

  def test_is_a_closed_set
    assert_raises(NoMethodError) { CodeList.new(id: "BR-CL-99", lists: []) }
    assert_raises(NoMethodError) { CodeList[id: "BR-CL-99", lists: []] }
    assert_raises(NoMethodError) { CodeList::UNIT.with(id: "BR-CL-99", lists: []) }
  end

  # UBL states BT-8 in UNTDID 2005, CII in UNTDID 2475
  def test_the_codes_depend_on_the_syntax
    assert CodeList::TAX_POINT_DATE.at("BT-0").kept_by?("35", UBL)
    refute CodeList::TAX_POINT_DATE.at("BT-0").kept_by?("35", CII)
    assert CodeList::TAX_POINT_DATE.at("BT-0").kept_by?("29", CII)
  end

  def test_reads_a_code_as_the_schematron_does
    assert CodeList::UNIT.at("BT-0").kept_by?(" C62 ", UBL)
    refute CodeList::UNIT.at("BT-0").kept_by?("Stk", UBL)
    refute CodeList::MIME.at("BT-0").kept_by?(" application/pdf ", UBL)
    assert CodeList::VAT_EXEMPTION_REASON.at("BT-0").kept_by?("vatex-eu-ic", UBL)
  end
end
