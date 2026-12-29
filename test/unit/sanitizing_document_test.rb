require "test_helper"
require "zugpferd/sanitizing_document"

class SanitizingDocumentTest < Minitest::Test
  include SampleInvoice

  # Word stores a manual line break as a vertical tab, a page break as a form feed
  def test_writes_a_vertical_tab_and_a_form_feed_as_a_line_feed
    assert_equal "Zeile 1\nZeile 2\nZeile 3", text_of("Zeile 1\vZeile 2\fZeile 3")
  end

  def test_removes_the_other_characters_xml_does_not_allow
    assert_equal "abcd", text_of("a\u0000b\u0002c\uFFFEd\uFFFF")
    assert_equal "", text_of((0..31).reject { |code| [9, 10, 11, 12, 13].include?(code) }.pack("U*"))
  end

  def test_keeps_the_characters_xml_allows
    text = "Tab\t, line feed\n, carriage return\r, ä, €, \u{1F600}, \uFFFD"

    assert_equal text, text_of(text)
  end

  # Every text of the models passes the document: a character that is not
  # allowed in any of them leaves the output as it is without it
  def test_writers_clean_every_string_of_a_document
    {Zugpferd::UBL::Writer => [build_sample_invoice, build_sample_credit_note],
     Zugpferd::CII::Writer => [build_sample_invoice]}.each do |writer, documents|
      documents.each do |document|
        clean = writer.new.write(document)
        strings = dirty_strings!(document)

        assert_operator strings, :>=, 30, "strings of the sample document"
        assert_equal clean, writer.new.write(document), writer.name
      end
    end
  end

  def test_removes_a_null_byte_from_an_attribute_value
    xml = build { |b| b.Quantity("1", unitCode: "C\u000062") }

    assert_equal "C62", parse(xml).root["unitCode"]
  end

  # A surrogate is no valid UTF-8
  def test_raises_for_a_surrogate
    error = assert_raises(ArgumentError) { build { |b| b.Note("a\xED\xA0\x80b") } }

    assert_equal "Cannot write Note: its text is no valid UTF-8", error.message
  end

  def test_cleans_attribute_values
    xml = build { |b| b.Quantity("1", unitCode: "C\u000262", note: "a\vb") }
    quantity = parse(xml).root

    assert_equal "C62", quantity["unitCode"]
    assert_equal "a\nb", quantity["note"]
  end

  def test_cleans_text_and_cdata_nodes
    xml = build { |b|
      b.Note {
        b.text("a\u0002b\vc")
        b.cdata("d\u0000e")
      }
    }

    assert_equal "ab\ncde", parse(xml).root.text
  end

  def test_leaves_namespaces_and_values_that_are_no_strings_alone
    xml = build { |b| b.Invoice("xmlns:cbc" => "urn:example") { b["cbc"].ID(42) } }

    assert_equal "42", parse(xml).at_xpath("//cbc:ID", "cbc" => "urn:example").text
  end

  # A String in another encoding is converted, as Nokogiri does
  def test_converts_a_valid_string_in_another_encoding
    assert_equal "Müller", text_of("Müller".encode("ISO-8859-1"))
    assert_equal "Müller", text_of("Müller".encode("UTF-16LE"))
  end

  # String#scrub would print "M\uFFFDller" on the invoice
  def test_raises_for_a_text_that_is_no_valid_utf8_and_names_the_element
    error = assert_raises(ArgumentError) { build { |b| b.Note("M\xFCller") } }
    assert_equal "Cannot write Note: its text is no valid UTF-8", error.message

    error = assert_raises(ArgumentError) { build { |b| b.Note("M\xFCller".b) } }
    assert_equal "Cannot write Note: its text is no valid ASCII-8BIT", error.message
  end

  def test_raises_for_an_attribute_value_that_is_no_valid_utf8_and_names_it
    error = assert_raises(ArgumentError) { build { |b| b.Quantity("1", unitCode: "C62\xFF") } }

    assert_equal "Cannot write attribute unitCode of Quantity: its text is no valid UTF-8", error.message
  end

  private

  def build(&block)
    Nokogiri::XML::Builder.new({encoding: "UTF-8"}, Zugpferd::SanitizingDocument.new, &block).to_xml
  end

  def parse(xml)
    Nokogiri::XML(xml) { |config| config.strict }
  end

  def text_of(text)
    parse(build { |b| b.Note(text) }).root.text
  end

  # Puts U+0002 and a null byte into every String the models of a document
  # hold, but the type code (BT-3): the writers choose the root element by it
  # before they write.
  #
  # @return [Integer] the number of strings
  def dirty_strings!(object, seen = {}.compare_by_identity)
    return 0 if seen[object]

    seen[object] = true
    object.instance_variables.sum do |name|
      value = object.instance_variable_get(name)
      case value
      when String
        next 0 if name == :@type_code

        object.instance_variable_set(name, "\u0002#{value[0, 1]}\u0000#{value[1..]}")
        1
      when Array then value.sum { |item| dirty_strings!(item, seen) }
      else value.class.name.to_s.start_with?("Zugpferd::Model") ? dirty_strings!(value, seen) : 0
      end
    end
  end
end
