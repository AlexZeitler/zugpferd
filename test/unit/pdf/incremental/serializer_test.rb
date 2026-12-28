require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalSerializerTest < Minitest::Test
  Serializer = Zugpferd::PDF::Incremental::Serializer

  def test_writes_names_and_escapes_delimiters_and_non_ascii
    assert_equal "/Catalog", Serializer.dump(:Catalog)
    assert_equal "/text#2Fxml", Serializer.dump(:"text/xml")
    assert_equal "/A#20B#23C", Serializer.dump(:"A B#C")
    assert_equal "/M#C3#BCller", Serializer.dump(:Müller)
  end

  def test_writes_strings_as_hex
    assert_equal "<28293c3e>", Serializer.dump("()<>")
    assert_equal "<feff00fc>", Serializer.dump("\xFE\xFF\x00\xFC".b)
  end

  def test_writes_numbers_without_exponents_or_trailing_zeros
    assert_equal "42", Serializer.dump(42)
    assert_equal "-1.5", Serializer.dump(-1.5)
    assert_equal "0.000001", Serializer.dump(1e-6)
    assert_equal "3", Serializer.dump(3.0)
  end

  def test_refuses_numbers_pdf_cannot_hold
    assert_raises(ArgumentError) { Serializer.dump(Float::NAN) }
    assert_raises(ArgumentError) { Serializer.dump(Float::INFINITY) }
  end

  def test_writes_references_dictionaries_and_arrays
    dictionary = { Type: :Catalog, Pages: PDF::Reader::Reference.new(3, 0), Kids: [1, true, nil] }

    assert_equal "<</Type /Catalog /Pages 3 0 R /Kids [1 true null]>>", Serializer.dump(dictionary)
  end

  def test_output_reads_back_with_pdf_reader
    object = { Name: :"a/b", Text: "(x)".b, List: [1.25, false], Nested: { Ref: PDF::Reader::Reference.new(7, 2) } }
    buffer = PDF::Reader::Buffer.new(StringIO.new(Serializer.dump(object)))

    assert_equal object, PDF::Reader::Parser.new(buffer).parse_token
  end

  def test_refuses_other_objects
    assert_raises(ArgumentError) { Serializer.dump(Object.new) }
  end
end
