require "test_helper"

# A credit note with a type code other than 381 passes the EN 16931 rules.
# XRechnung recommends 381 only (BR-DE-17), which is a warning.
class CreditNoteTypeCodeTest < Minitest::Test
  include SampleInvoice
  include ValidatorHelper

  def test_ubl_credit_note_with_code_396_has_no_fatal_errors
    assert_no_fatals Zugpferd::UBL::Writer.new.write(credit_note_396), %i[cen_ubl xrechnung_ubl]
  end

  def test_cii_credit_note_with_code_396_has_no_fatal_errors
    assert_no_fatals Zugpferd::CII::Writer.new.write(credit_note_396), %i[cen_cii xrechnung_cii]
  end

  private

  def credit_note_396
    build_sample_credit_note.tap { |cn| cn.type_code = "396" }
  end

  def assert_no_fatals(xml, rule_sets)
    errors = schematron_validator.validate_all(xml, rule_sets:)
    fatals = errors.select { |e| e.flag == "fatal" }

    assert_empty fatals, fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
    assert_includes errors.map(&:id), "BR-DE-17"
  end
end
