require "test_helper"

# The serializers of the syntax layer write what they are given, and write
# exactly what the writers wrote before: for every document of the
# XRechnung test suite, through Conversion::DocumentAdapter, and for outgoing
# documents that use every term Builder holds, through
# Builder::DocumentAdapter, without a Model in between.
class SyntaxSerializersTest < Minitest::Test
  include ValidatorHelper
  include OutgoingDocuments

  Syntax = Zugpferd::Syntax
  Document = Zugpferd::Document
  Builder = Zugpferd::Builder

  PATHS = {
    Zugpferd::SyntaxBinding::UBL_2_1 => [Zugpferd::UBL::Writer, Syntax::UBL::Serializer],
    Zugpferd::SyntaxBinding::CII_D16B => [Zugpferd::CII::Writer, Syntax::CII::Serializer]
  }.freeze

  # The XRechnung target of each syntax
  TARGETS = {Zugpferd::SyntaxBinding::UBL_2_1 => Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL, Zugpferd::SyntaxBinding::CII_D16B => Zugpferd::Builder::Target::XRECHNUNG_3_0_CII}.freeze

  FIXTURE_DIRECTORIES = %w[business-cases/standard business-cases/extension technical-cases/cius technical-cases/cvd].freeze

  def test_converting_writes_what_the_writers_wrote_for_the_test_suite
    skip "run bin/setup-schemas" unless testsuite_available?

    fixtures = FIXTURE_DIRECTORIES.flat_map { |directory| Dir[File.join(testsuite_path, "src/test", directory, "*.xml")] }
    refute_empty fixtures
    fixtures.sort.each do |fixture|
      reader = fixture.end_with?("_ubl.xml") ? Zugpferd::UBL::Reader : Zugpferd::CII::Reader
      model = reader.new.read(File.read(fixture))
      PATHS.each do |syntax, (writer, serializer)|
        assert_same_output(-> { writer.new.write(model) },
          -> { serializer.new.serialize(Zugpferd::Conversion::DocumentAdapter.document(model)) },
          "#{File.basename(fixture)} as #{syntax}")
      end
    end
  end

  def test_issuing_writes_what_the_writers_wrote_without_a_model
    outgoing_documents.each do |name, document|
      PATHS.each do |syntax, (writer, _serializer)|
        in_syntax = document.with(target: TARGETS.fetch(syntax))
        assert_equal writer.new.write(in_syntax), in_syntax.to_xml, "#{name} as #{syntax}"
      end
    end
  end

  # No policy: a code outside its list and an unrounded amount are written
  # as they are, and the serializer raises only for what the syntax has no
  # place for
  def test_the_serializers_check_nothing
    document = Builder::DocumentAdapter.document(outgoing_documents.fetch("category S"))
    line = document.line_items.first
    document = document.with(line_items: [line.with(unit_code: "Stk", line_extension_amount: BigDecimal("10.005"))])

    PATHS.each_value do |(_writer, serializer)|
      xml = serializer.new.serialize(document)

      assert_includes xml, "Stk"
      assert_includes xml, "10.005"
    end
  end

  def test_the_serializers_refuse_what_the_syntax_has_no_place_for
    document = Builder::DocumentAdapter.document(outgoing_documents.fetch("category S"))
    preceding = Document::PrecedingInvoice.new(number: "RE-0", issue_date: nil)
    document = document.with(preceding_invoices: [preceding, preceding.with(number: "RE-00")])

    error = assert_raises(Zugpferd::UnwritableValueError) { Syntax::CII::Serializer.new.serialize(document) }
    assert_equal "BG-3", error.business_term
    assert Syntax::UBL::Serializer.new.serialize(document)
  end

  # An adapter gives every business term, nil where it has none, so that a
  # forgotten one fails and is not dropped
  def test_every_term_is_required
    assert_raises(ArgumentError) { Document::Note.new(content: "x") }
  end

  private

  def assert_same_output(old, new, message)
    expected = begin
      old.call
    rescue Zugpferd::UnwritableValueError => error
      return assert_raises(Zugpferd::UnwritableValueError, message) { new.call }.then do |raised|
        assert_equal error.message, raised.message, message
      end
    end
    assert_equal expected, new.call, message
  end
end
