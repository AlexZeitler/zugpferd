require "test_helper"

# Validates BG-24 additional supporting documents (embedded attachment +
# external URI) against UBL 2.1 Invoice/CreditNote XSD, CII D16B XSD,
# CEN EN 16931 Schematron, and XRechnung 3.0 Schematron.
class AdditionalDocumentsIntegrationTest < Minitest::Test
  include SampleInvoice
  include ValidatorHelper

  def test_ubl_invoice_with_additional_documents_is_valid
    invoice = with_additional_documents(build_sample_invoice)
    xml = Zugpferd::UBL::Writer.new.write(invoice)

    assert_valid xml, schema_key: :ubl_invoice, rule_sets: %i[cen_ubl xrechnung_ubl]
  end

  def test_ubl_credit_note_with_additional_documents_is_valid
    credit_note = with_additional_documents(build_sample_credit_note)
    xml = Zugpferd::UBL::Writer.new.write(credit_note)

    assert_valid xml, schema_key: :ubl_credit_note, rule_sets: %i[cen_ubl xrechnung_ubl]
  end

  def test_cii_invoice_with_additional_documents_is_valid
    invoice = with_additional_documents(build_sample_invoice)
    xml = Zugpferd::CII::Writer.new.write(invoice)

    assert_valid xml, schema_key: :cii, rule_sets: %i[cen_cii xrechnung_cii]
  end

  private

  def with_additional_documents(doc)
    doc.additional_documents << Zugpferd::Model::AdditionalDocument.new(
      id: "TIMESHEET-001",
      description: "Timesheet January 2024",
      content: "%PDF-1.4\n%EOF\n",
      mime_code: "application/pdf",
      filename: "timesheet-001.pdf",
    )
    doc.additional_documents << Zugpferd::Model::AdditionalDocument.new(
      id: "SPEC-002",
      description: "External specification",
      external_uri: "https://example.com/spec-002.pdf",
    )
    doc
  end

  def assert_valid(xml, schema_key:, rule_sets:)
    schema_errors = schema_validator.validate(xml, schema_key:)
    assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"

    errors = schematron_validator.validate_all(xml, rule_sets:)
    fatal = errors.select { |e| e.flag == "fatal" }
    assert_empty fatal, "Fatal Schematron errors:\n#{fatal.map { |e| "[#{e.id}] #{e.text}" }.join("\n")}"
  end
end
