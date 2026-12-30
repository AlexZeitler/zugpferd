require "pathname"
require "stringio"

# Tests on reading a Nokogiri::XML::Document that the caller parsed itself,
# shared by the UBL and CII reader tests. The including test defines
#
# - +FIXTURES+: paths of XML files the reader can read
# - +ATTACHMENT_PATH+: XPath of the BT-125 element in the XML that the writer
#   produces for an invoice with an attachment
# - +REQUIRED_AMOUNT_PATH+: XPath of a mandatory amount in the XML that the
#   writer produces for {SampleInvoice#build_sample_invoice}
# - +NAMESPACES+: the namespaces for these XPaths
# - +new_reader+ and +new_writer+
#
# The including test also includes +XmlHelper+, +SampleInvoice+ and
# +ModelComparison+.
module DocumentReadingTests
  # libxml2 refuses a text node above 10 MB unless XML_PARSE_HUGE is set
  HUGE_TEXT_LIMIT = 10_000_000

  # Raw bytes whose Base64 form is above that limit
  HUGE_ATTACHMENT = ("\x00\x01\x02".b * 2_900_000)

  def test_reads_a_document_as_it_reads_the_string
    self.class::FIXTURES.each do |path|
      xml = File.read(path)

      assert_same_model new_reader.read(xml), new_reader.read(Nokogiri::XML(xml)),
        message: "#{File.basename(path)} was read differently"
    end
  end

  def test_does_not_modify_the_document
    self.class::FIXTURES.each do |path|
      document = Nokogiri::XML(File.read(path))
      before = document.to_xml

      new_reader.read(document)

      assert_equal before, document.to_xml, "#{File.basename(path)} was modified"
    end
  end

  def test_string_with_a_huge_attachment_still_fails
    xml = new_writer.write(invoice_with_huge_attachment)
    assert_operator attachment_text_length(xml), :>, HUGE_TEXT_LIMIT

    assert_raises(Nokogiri::XML::SyntaxError) { new_reader.read(xml) }
  end

  def test_reads_a_document_with_a_huge_attachment_parsed_with_huge
    xml = new_writer.write(invoice_with_huge_attachment)
    document = Nokogiri::XML(xml, nil, nil, Nokogiri::XML::ParseOptions::DEFAULT_XML | Nokogiri::XML::ParseOptions::HUGE)
    before = document.to_xml

    doc = new_reader.read(document)

    without_attachment = new_reader.read(new_writer.write(build_sample_invoice))
    assert_same_model without_attachment, doc, except: [:additional_documents]
    assert_equal 1, doc.additional_documents.size
    assert_equal HUGE_ATTACHMENT, doc.additional_documents.first.content
    assert_equal before, document.to_xml
  end

  def test_raises_invalid_value_error_for_a_document
    xml = replace_text(new_writer.write(invoice_with_attachment), self.class::ATTACHMENT_PATH,
      "not base64!", self.class::NAMESPACES)

    error = assert_raises(Zugpferd::InvalidValueError) { new_reader.read(Nokogiri::XML(xml)) }
    assert_equal "BT-125", error.business_term
  end

  def test_raises_missing_value_error_for_a_document
    xml = remove_element(new_writer.write(build_sample_invoice), self.class::REQUIRED_AMOUNT_PATH,
      self.class::NAMESPACES)

    assert_raises(Zugpferd::MissingValueError) { new_reader.read(Nokogiri::XML(xml)) }
  end

  # The entity is not resolved, so the invoice number would be read as empty
  def test_rejects_a_document_type_declaration
    xml = File.read(self.class::FIXTURES.first).sub(/\A(<\?xml.*?\?>)?/m) do |declaration|
      %(#{declaration}<!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/hosts">]>)
    end

    [xml, Nokogiri::XML(xml)].each do |input|
      assert_raises(Zugpferd::DoctypeError) { new_reader.read(input) }
    end
  end

  def test_rejects_a_document_without_root_element
    error = assert_raises(ArgumentError) { new_reader.read(Nokogiri::XML::Document.new) }

    assert_includes error.message, "no root element"
  end

  # The HTML parsers drop the namespaces: the reader would find none of its
  # elements and return an empty model
  def test_rejects_html_documents
    xml = File.read(self.class::FIXTURES.first)
    [Nokogiri::HTML4(xml), Nokogiri::HTML5(xml)].each do |document|
      error = assert_raises(ArgumentError, "#{document.class} was accepted") { new_reader.read(document) }

      assert_includes error.message, document.class.to_s
    end
  end

  # Everything but a document goes to Nokogiri, which also reads these
  def test_reads_files_and_streams_as_it_reads_the_string
    self.class::FIXTURES.each do |path|
      xml = File.read(path)
      expected = new_reader.read(xml)

      File.open(path) { |file| assert_same_model expected, new_reader.read(file), message: "File was read differently" }
      assert_same_model expected, new_reader.read(StringIO.new(xml)), message: "StringIO was read differently"
      assert_same_model expected, new_reader.read(Pathname.new(path)), message: "Pathname was read differently"
    end
  end

  def test_other_arguments_fail_in_nokogiri_as_before
    assert_raises(Nokogiri::XML::SyntaxError) { new_reader.read(nil) }
    assert_raises(Nokogiri::XML::SyntaxError) { new_reader.read(Nokogiri::XML(File.read(self.class::FIXTURES.first)).root) }
  end

  private

  def invoice_with_huge_attachment
    invoice = build_sample_invoice
    invoice.additional_documents << Zugpferd::Model::AdditionalDocument.new(
      id: "DOC-HUGE",
      content: HUGE_ATTACHMENT,
      mime_code: "application/pdf",
      filename: "huge.pdf"
    )
    invoice
  end

  # Length of the BT-125 text in +xml+, measured without parsing it
  def attachment_text_length(xml)
    xml[/>([A-Za-z0-9+\/=]{1000,})</, 1].length
  end
end
