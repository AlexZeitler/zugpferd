require "test_helper"

# The type code (BT-3) decides the model class when reading, and in UBL
# whether a document is written as <Invoice> or <CreditNote>.
class DocumentTypesTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include ValidatorHelper
  include Zugpferd::Model

  CN_NS = {
    "cn" => "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
    "cac" => UBL_NS["cac"],
    "cbc" => UBL_NS["cbc"],
  }.freeze

  def test_maps_every_credit_note_code_of_en16931_to_credit_note
    %w[81 83 261 262 296 308 381 396 420 458 532].each do |code|
      assert_equal CreditNote, DocumentTypes.class_for(code), code
      assert DocumentTypes.credit_note?(code), code
    end
  end

  def test_maps_other_known_codes
    assert_equal CorrectedInvoice, DocumentTypes.class_for("384")
    assert_equal SelfBilledInvoice, DocumentTypes.class_for("389")
    assert_equal PartialInvoice, DocumentTypes.class_for("326")
    assert_equal PrepaymentInvoice, DocumentTypes.class_for("386")
  end

  def test_maps_unknown_and_missing_codes_to_invoice
    %w[380 875 999].each { |code| assert_equal Invoice, DocumentTypes.class_for(code), code }
    assert_equal Invoice, DocumentTypes.class_for(nil)
    refute DocumentTypes.credit_note?("380")
  end

  def test_ignores_surrounding_whitespace
    assert_equal CreditNote, DocumentTypes.class_for(" 396\n")
  end

  def test_accepts_an_integer_code
    assert_equal CreditNote, DocumentTypes.class_for(381)
    assert DocumentTypes.credit_note?(381)
  end

  def test_cii_reader_keeps_its_type_code_map
    assert_same DocumentTypes::CLASSES, Zugpferd::CII::Reader::TYPE_CODE_MAP
  end

  # CII

  def test_cii_reads_a_credit_note_code_other_than_381_as_credit_note
    doc = cii_roundtrip(credit_note("396"))

    assert_instance_of CreditNote, doc
    assert_equal "396", doc.type_code
  end

  def test_cii_still_reads_corrected_invoice
    assert_instance_of CorrectedInvoice, cii_roundtrip(document(CorrectedInvoice))
  end

  # UBL

  def test_ubl_writes_a_credit_note_code_other_than_381_as_credit_note
    xml = parse_xml(Zugpferd::UBL::Writer.new.write(credit_note("396")))

    assert_equal "CreditNote", xml.root.name
    assert_equal "396", xpath_text(xml, "/cn:CreditNote/cbc:CreditNoteTypeCode", CN_NS)
  end

  def test_ubl_writes_an_integer_credit_note_code_as_credit_note
    xml = parse_xml(Zugpferd::UBL::Writer.new.write(credit_note(381)))

    assert_equal "CreditNote", xml.root.name
    assert_equal "381", xpath_text(xml, "/cn:CreditNote/cbc:CreditNoteTypeCode", CN_NS)
  end

  def test_ubl_credit_note_with_code_396_matches_the_xsd
    skip "Schemas not available, run bin/setup-schemas" unless Dir.exist?(schemas_path)

    errors = schema_validator.validate(Zugpferd::UBL::Writer.new.write(credit_note("396")),
                                       schema_key: :ubl_credit_note)
    assert_empty errors, errors.map { |e| " #{e}" }.join("\n")
  end

  def test_ubl_reads_a_credit_note_code_other_than_381_as_credit_note
    doc = ubl_roundtrip(credit_note("396"))

    assert_instance_of CreditNote, doc
    assert_equal "396", doc.type_code
  end

  def test_ubl_reads_the_class_of_the_type_code_from_an_invoice
    assert_instance_of CorrectedInvoice, ubl_roundtrip(document(CorrectedInvoice))
    assert_instance_of SelfBilledInvoice, ubl_roundtrip(document(SelfBilledInvoice))
  end

  def test_ubl_reads_an_invoice_with_a_credit_note_code_as_credit_note
    # EN 16931 allows 81 in cbc:InvoiceTypeCode as well
    xml = parse_xml(Zugpferd::UBL::Writer.new.write(build_sample_invoice))
    xml.at_xpath("/ubl:Invoice/cbc:InvoiceTypeCode", UBL_NS).content = "81"
    doc = Zugpferd::UBL::Reader.new.read(xml.to_xml)

    assert_instance_of CreditNote, doc
    assert_equal "81", doc.type_code
  end

  def test_ubl_reads_a_credit_note_element_as_credit_note
    assert_instance_of CreditNote, ubl_roundtrip(build_sample_credit_note)
  end

  private

  def credit_note(type_code)
    document(CreditNote).tap { |doc| doc.type_code = type_code }
  end

  # The sample invoice with the class and default type code of +model_class+
  def document(model_class)
    sample = build_sample_invoice
    doc = model_class.new(number: sample.number, issue_date: sample.issue_date)
    %i[due_date customization_id profile_id currency_code buyer_reference seller buyer line_items
       tax_breakdown monetary_totals payment_instructions].each do |attr|
      doc.public_send(:"#{attr}=", sample.public_send(attr))
    end
    doc
  end

  def ubl_roundtrip(doc)
    Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(doc))
  end

  def cii_roundtrip(doc)
    Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(doc))
  end
end
