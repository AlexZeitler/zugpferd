require "test_helper"

# The ways out that Zugpferd::UnwritableValueError names give a valid document.
#
# The XRechnung rules require payment instructions (BG-16, BR-DE-1), so a
# document without them is checked against the CEN rules only.
class UnwritableValuesIntegrationTest < Minitest::Test
  include SampleInvoice
  include ValidatorHelper
  include Zugpferd::Model

  def test_cii_with_one_preceding_invoice_and_the_other_in_the_note_is_valid
    invoice = build_sample_invoice
    invoice.preceding_invoices << preceding_invoice("RE-0001")
    invoice.notes << InvoiceNote.new(content: "Also corrects RE-0002")

    assert_valid Zugpferd::CII::Writer.new.write(invoice), :cii, %i[cen_cii xrechnung_cii]
  end

  def test_ubl_with_several_preceding_invoices_is_valid
    invoice = build_sample_invoice
    invoice.preceding_invoices.push(preceding_invoice("RE-0001"), preceding_invoice("RE-0002"))

    assert_valid Zugpferd::UBL::Writer.new.write(invoice), :ubl_invoice, %i[cen_ubl xrechnung_ubl]
  end

  def test_ubl_credit_note_with_due_date_and_payment_means_code_is_valid
    credit_note = build_sample_credit_note
    credit_note.payment_instructions = PaymentInstructions.new(payment_means_code: "1")

    assert_valid Zugpferd::UBL::Writer.new.write(credit_note), :ubl_credit_note, %i[cen_ubl]
  end

  def test_cii_credit_note_with_due_date_and_no_payment_instructions_is_valid
    credit_note = build_sample_credit_note
    credit_note.payment_instructions = nil

    assert_valid Zugpferd::CII::Writer.new.write(credit_note), :cii, %i[cen_cii]
  end

  # 10 is cash, which needs no account
  {ubl_invoice: [Zugpferd::UBL::Writer, :cen_ubl], cii: [Zugpferd::CII::Writer, :cen_cii]}.each do |schema_key, (writer, rules)|
    define_method("test_#{schema_key}_without_account_name_and_provider_is_valid") do
      invoice = build_sample_invoice
      invoice.payment_instructions = PaymentInstructions.new(payment_means_code: "10")

      assert_valid writer.new.write(invoice), schema_key, [rules]
    end
  end

  private

  def preceding_invoice(number)
    PrecedingInvoice.new(number: number, issue_date: Date.new(2023, 12, 1))
  end

  def assert_valid(xml, schema_key, rule_sets)
    schema_errors = schema_validator.validate(xml, schema_key: schema_key)
    assert_empty schema_errors, "XSD errors:\n#{schema_errors.join("\n")}"

    fatal = schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |e| e.flag == "fatal" }
    assert_empty fatal, "Fatal Schematron errors:\n#{fatal.map { |e| "[#{e.id}] #{e.text}" }.join("\n")}"
  end
end
