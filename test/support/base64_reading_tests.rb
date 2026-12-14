# Tests on how a reader decodes embedded supporting documents (BT-125), shared
# by the UBL and CII reader tests. The including test defines
#
# - +ATTACHMENT_PATH+: XPath of the BT-125 element in the XML that the writer
#   produces for {#invoice_with_attachment}
# - +read_attachment_with(value)+: writes that invoice, sets the BT-125 element
#   to +value+ and reads the result
#
# The including test also includes +SampleInvoice+ and +DecimalReadingTests+,
# whose +read_with_child_element+ it uses.
module Base64ReadingTests
  BT_125 = "BT-125"

  VALID_BASE64 = {
    "SGVsbG8=" => "Hello".b,
    "SGVs\nbG8=" => "Hello".b,
    "  SGVs\r\n\tbG8=  " => "Hello".b,
    "" => "".b,
    " \n " => "".b,
  }.freeze

  INVALID_BASE64 = [
    "not base64!",
    "SGVsbG8",
    "SGVsbG8==",
    "SGVsbG=",
    "AB==",
    "SGVsbG8=SGVs",
    "SGVs\u00A0bG8=",
    "SGVs_bG8=",
  ].freeze

  def test_reads_valid_base64_attachments
    VALID_BASE64.each do |value, expected|
      doc = read_attachment_with(value)

      assert_equal expected, doc.additional_documents.first.content, "#{value.inspect} was misread"
    end
  end

  def test_rejects_invalid_base64_attachments
    INVALID_BASE64.each do |value|
      error = assert_raises(Zugpferd::InvalidValueError, "#{value.inspect} was read") do
        read_attachment_with(value)
      end
      assert_equal BT_125, error.business_term
      assert_equal value, error.value
    end
  end

  def test_rejects_child_elements_in_attached_document
    error = assert_raises(Zugpferd::InvalidValueError) do
      read_with_child_element(invoice_with_attachment, self.class::ATTACHMENT_PATH)
    end

    assert_equal BT_125, error.business_term
    assert_includes error.message, "child elements"
  end

  private

  def invoice_with_attachment
    invoice = build_sample_invoice
    invoice.additional_documents << Zugpferd::Model::AdditionalDocument.new(
      id: "DOC-001",
      content: "Hello",
      mime_code: "application/pdf",
      filename: "doc.pdf",
    )
    invoice
  end
end
