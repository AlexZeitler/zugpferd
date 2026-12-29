require "test_helper"

# Payment terms (BT-20) are valid without payment instructions (BG-16)
class PaymentTermsTest < Minitest::Test
  include SampleInvoice
  include ValidatorHelper

  def test_ubl_invoice_with_payment_terms_only_is_valid
    assert_valid Zugpferd::UBL::Writer.new.write(invoice_with_payment_terms_only),
                 schema_key: :ubl_invoice, rule_set: :cen_ubl
  end

  # Without payment instructions, a UBL credit note has no place for the due
  # date (BT-9), and the writer refuses it. The payment terms alone meet
  # BR-CO-25
  def test_ubl_credit_note_with_payment_terms_only_is_valid
    credit_note = build_sample_credit_note.tap { |cn| terms_only(cn) }
    credit_note.due_date = nil

    assert_valid Zugpferd::UBL::Writer.new.write(credit_note), schema_key: :ubl_credit_note, rule_set: :cen_ubl
  end

  def test_cii_invoice_with_payment_terms_only_is_valid
    assert_valid Zugpferd::CII::Writer.new.write(invoice_with_payment_terms_only),
                 schema_key: :cii, rule_set: :cen_cii
  end

  private

  def invoice_with_payment_terms_only
    build_sample_invoice.tap { |invoice| terms_only(invoice) }
  end

  def terms_only(document)
    document.payment_instructions = nil
    document.payment_terms = "Zahlbar in 14 Tagen"
  end

  def assert_valid(xml, schema_key:, rule_set:)
    schema_errors = schema_validator.validate(xml, schema_key:)
    assert_empty schema_errors, schema_errors.map { |e| " #{e}" }.join("\n")

    fatals = schematron_validator.validate(xml, rule_set:).select { |e| e.flag == "fatal" }
    assert_empty fatals, fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
  end
end
