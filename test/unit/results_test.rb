require "test_helper"
require "zugpferd/pdf"
require "zugpferd/validation/mustang_validator"
require "zugpferd/validation/pdf_validator"

# The results the extractor and the validators return (Data.define).
class ResultsTest < Minitest::Test
  RESULTS = {
    Zugpferd::PDF::Extractor::Result => { xml: "<x/>", filename: "factur-x.xml", syntax: nil },
    Zugpferd::Validation::MustangValidator::Result => { valid: true, output: "ok" },
    Zugpferd::Validation::PdfValidator::Result => { compliant: false, failures: [] },
    Zugpferd::Validation::SchematronValidator::Result => {
      id: "BR-CO-25", location: "/Invoice", text: "Payment terms or due date", flag: "fatal",
    },
  }.freeze

  def test_holds_what_it_was_given
    RESULTS.each do |result_class, members|
      result = result_class.new(**members)

      members.each { |member, value| assert_equal value, result.public_send(member), "#{result_class}##{member}" }
      assert_equal members, result.to_h, result_class.name
    end
  end

  def test_is_frozen_and_has_no_writers
    RESULTS.each do |result_class, members|
      result = result_class.new(**members)

      assert_predicate result, :frozen?, result_class.name
      members.each_key { |member| refute_respond_to result, :"#{member}=", "#{result_class}##{member}=" }
    end
  end

  # A Struct with keyword_init: true set a forgotten member to nil
  def test_raises_for_a_missing_member
    RESULTS.each do |result_class, members|
      missing, = members.keys
      error = assert_raises(ArgumentError, result_class.name) { result_class.new(**members.except(missing)) }

      assert_equal "missing keyword: :#{missing}", error.message
    end
  end

  def test_takes_nil_for_a_member
    RESULTS.each do |result_class, members|
      member, = members.keys

      assert_nil result_class.new(**members, member => nil).public_send(member), result_class.name
    end
  end

  def test_raises_for_an_unknown_member
    RESULTS.each do |result_class, members|
      assert_raises(ArgumentError, result_class.name) { result_class.new(**members, unknown: 1) }
    end
  end

  def test_compares_by_value
    RESULTS.each do |result_class, members|
      assert_equal result_class.new(**members), result_class.new(**members), result_class.name
    end
  end

  def test_extractor_result_keeps_read_and_its_private_helper
    result = Zugpferd::PDF::Extractor::Result.new(xml: "<CrossIndustryDocument/>", filename: "ZUGFeRD-invoice.xml", syntax: nil)

    error = assert_raises(Zugpferd::PDF::Extractor::UnsupportedSyntax) { result.read }
    assert_match(/ZUGFeRD 1\.0/, error.message)
    refute_respond_to result, :unsupported_message
  end
end
