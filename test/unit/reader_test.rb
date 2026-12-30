require "test_helper"

class ReaderTest < Minitest::Test
  include ValidatorHelper

  # The only documents of the XRechnung test suite that hold more than
  # zugpferd reads: sub invoice lines and third party payments of the
  # extension, and a VAT exemption reason at a line
  WITH_UNREAD = %w[
    01.21a-INVOICE_uncefact.xml 04.01a-INVOICE_ubl.xml 04.02a-INVOICE_ubl.xml 04.03a-INVOICE_ubl.xml
    04.04a-INVOICE_ubl.xml 05.01a-INVOICE_ubl.xml
  ].freeze

  def test_finds_the_syntax
    ubl = Zugpferd::Reader.read(fixture("ubl/invoice.xml"))
    cii = Zugpferd::Reader.read(fixture("cii/invoice.xml"))

    assert_equal [Zugpferd::SyntaxBinding::UBL_2_1, Zugpferd::SyntaxBinding::CII_D16B], [ubl.syntax, cii.syntax]
    assert_equal [Zugpferd::Model::Invoice] * 2, [ubl, cii].map { |reading| reading.document.class }
    assert_empty ubl.unread + cii.unread
  end

  def test_refuses_another_syntax
    error = assert_raises(Zugpferd::UnknownSyntaxError) { Zugpferd::Reader.read("<Order/>") }

    assert_equal "Order", error.root
  end

  def test_refuses_malformed_xml
    assert_raises(Nokogiri::XML::SyntaxError) { Zugpferd::Reader.read("<Invoice><ID></Invoice>") }
  end

  def test_reports_an_element_no_business_term_took
    xml = fixture("ubl/invoice.xml").sub("<cbc:InvoiceTypeCode>", "<cbc:IssueTime>12:00:00</cbc:IssueTime>\\0")
    unread = Zugpferd::Reader.read(xml).unread

    assert_equal [["IssueTime", "12:00:00"]], unread.map { |element| [element.name, element.value] }
    assert_equal "12:00:00", Nokogiri::XML(xml).at_xpath(unread.first.path).text
  end

  def test_reports_what_is_lost_in_the_test_suite_and_nothing_else
    skip "run bin/setup-schemas" unless testsuite_available?

    paths = Dir[File.join(testsuite_path, "src/test/{business-cases,technical-cases}/*/*.xml")]
    assert_operator paths.size, :>=, 86
    with_unread = paths.reject { |path| Zugpferd::Reader.read(File.read(path)).unread.empty? }

    assert_equal WITH_UNREAD, with_unread.map { |path| File.basename(path) }.sort
  end

  private

  def fixture(path)
    File.read(File.expand_path("../fixtures/#{path}", __dir__))
  end
end
