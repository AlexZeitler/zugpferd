require "test_helper"

# Converting someone else's invoice: the converter reads it with the reader
# of its syntax and writes the target syntax with the serializer, which
# checks nothing. It reports what the target's Schematron will reject and
# refuses only what the target has no place for.
class ConversionTest < Minitest::Test
  include ValidatorHelper

  STANDARD = "src/test/business-cases/standard"

  def test_converts_cii_into_ubl_and_ubl_into_cii_valid
    skip "run bin/setup-schemas" unless testsuite_available?

    {
      "01.01a-INVOICE_uncefact.xml" => [Zugpferd::UBL::Converter, :ubl_invoice, %i[cen_ubl xrechnung_ubl]],
      "01.01a-INVOICE_ubl.xml" => [Zugpferd::CII::Converter, :cii, %i[cen_cii xrechnung_cii]]
    }.each do |fixture, (converter, schema_key, rule_sets)|
      result = converter.new.convert(File.read(File.join(testsuite_path, STANDARD, fixture)))

      assert_empty result.findings, fixture
      assert_empty schema_validator.validate(result.xml, schema_key: schema_key), fixture
      fatals = schematron_validator.validate_all(result.xml, rule_sets: rule_sets).select { |error| error.flag == "fatal" }
      assert_empty fatals.map(&:id), fixture
    end
  end

  # Not refused: the app gets the XML and what will be rejected in it
  def test_reports_what_the_target_rejects
    xml = Zugpferd::CII::Writer.new.write(sample_with_unit_code("Stk"))

    result = Zugpferd::UBL::Converter.new.convert(xml)

    assert_includes result.xml, 'unitCode="Stk"'
    assert_equal [["BT-130", "Stk"]], result.findings.map { |finding| [finding.business_term, finding.value] }
  end

  def test_refuses_zugferd_into_ubl
    model = sample_with_unit_code("C62")
    model.customization_id = "urn:cen.eu:en16931:2017#compliant#urn:factur-x.eu:1p0:basic"
    xml = Zugpferd::CII::Writer.new.write(model)

    error = assert_raises(Zugpferd::UnwritableValueError) { Zugpferd::UBL::Converter.new.convert(xml) }
    assert_equal "BT-24", error.business_term
    assert Zugpferd::CII::Converter.new.convert(xml)
  end

  # The CEN Schematron only warns about sub invoice lines (UBL-CR-646), so
  # nobody else would notice that they are gone
  def test_reports_what_the_result_does_not_hold
    skip "run bin/setup-schemas" unless testsuite_available?

    xml = File.read(File.join(testsuite_path, "src/test/business-cases/extension/04.01a-INVOICE_ubl.xml"))
    [Zugpferd::UBL::Converter, Zugpferd::CII::Converter].each do |converter|
      result = converter.new.convert(xml)

      assert_equal 13, result.unread.count { |element| element.name == "Name" && element.path.include?("SubInvoiceLine") }
    end
  end

  # What is missing stays missing: no empty element, and no 0
  def test_leaves_out_what_the_source_does_not_have
    {Zugpferd::CII::Writer => Zugpferd::UBL::Converter, Zugpferd::UBL::Writer => Zugpferd::CII::Converter}.each do |writer, converter|
      document = Nokogiri::XML(writer.new.write(sample_with_unit_code("C62")))
      document.xpath("//*[local-name()='IssueDate' or local-name()='IssueDateTime' or local-name()='PayableAmount' or local-name()='DuePayableAmount']").each(&:remove)
      result = Nokogiri::XML(converter.new.convert(document.to_xml).xml)

      # The XSD of CII requires the delivery, also an empty one
      assert_empty result.xpath("//*[not(*)][not(normalize-space())]").map(&:name) - ["ApplicableHeaderTradeDelivery"]
      assert_empty result.xpath("//*[local-name()='IssueDate' or local-name()='IssueDateTime' or local-name()='PayableAmount' or local-name()='DuePayableAmount']")
    end
  end

  def test_refuses_what_is_neither_ubl_nor_cii
    error = assert_raises(Zugpferd::UnknownSyntaxError) { Zugpferd::UBL::Converter.new.convert("<Order/>") }
    assert_equal "Order", error.root
  end

  private

  def sample_with_unit_code(unit_code)
    model = Object.new.extend(SampleInvoice).build_sample_invoice
    model.line_items.first.unit_code = unit_code
    model
  end
end
