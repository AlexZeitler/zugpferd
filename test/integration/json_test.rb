require "test_helper"

# Every document of the XRechnung test suite, read from UBL and from CII,
# to JSON and back.
class JsonTest < Minitest::Test
  include ValidatorHelper

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  testsuite_path = ENV.fetch(
    "XRECHNUNG_TESTSUITE_PATH",
    File.expand_path("../../vendor/testsuite", __dir__)
  )
  readers = { "_ubl.xml" => Zugpferd::UBL::Reader, "_uncefact.xml" => Zugpferd::CII::Reader }

  readers.each do |suffix, reader|
    Dir.glob(File.join(testsuite_path, "src/test/business-cases/standard/*#{suffix}")).sort.each do |fixture|
      name = File.basename(fixture, ".xml")

      define_method("test_json_of_#{name}") do
        doc = reader.new.read(File.read(fixture))
        parsed = JSON.parse(doc.to_json)

        assert_equal doc.as_json, parsed
        assert_equal doc.number, parsed["number"]
        assert_equal doc.issue_date.iso8601, parsed["issue_date"]
        assert_equal doc.monetary_totals.payable_amount, BigDecimal(parsed["monetary_totals"]["payable_amount"])
        assert_equal doc.line_items.map(&:line_extension_amount),
                     parsed["line_items"].map { |line| BigDecimal(line["line_extension_amount"]) }
        assert_equal doc.additional_documents.map(&:content),
                     parsed["additional_documents"].map { |document| document["content"]&.unpack1("m0") }
      end
    end
  end

  # Both syntaxes give one model. The CII files of the test suite carry some
  # optional totals as 0 that their UBL twins leave out, e.g. the rounding
  # amount (BT-114); the mandatory ones are the same
  MANDATORY_TOTALS = %w[line_extension_amount tax_exclusive_amount tax_inclusive_amount payable_amount].freeze

  def test_ubl_and_cii_give_the_same_number_and_totals
    pairs = testsuite_ubl_fixtures.map { |ubl| [ubl, ubl.sub("_ubl.xml", "_uncefact.xml")] }.select { |_, cii| File.exist?(cii) }
    refute_empty pairs

    pairs.each do |ubl, cii|
      from_ubl = JSON.parse(Zugpferd::UBL::Reader.new.read(File.read(ubl)).to_json)
      from_cii = JSON.parse(Zugpferd::CII::Reader.new.read(File.read(cii)).to_json)

      assert_equal from_ubl["number"], from_cii["number"], File.basename(ubl)
      assert_equal from_ubl["monetary_totals"].slice(*MANDATORY_TOTALS), from_cii["monetary_totals"].slice(*MANDATORY_TOTALS),
                   File.basename(ubl)
    end
  end
end
