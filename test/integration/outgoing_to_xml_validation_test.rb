require "test_helper"

# What Builder writes through the syntax layer, without a Model in
# between, is valid against the XSD and the Schematron of EN 16931 and
# XRechnung, as UBL and CII.
class OutgoingToXmlValidationTest < Minitest::Test
  include ValidatorHelper
  include OutgoingDocuments

  def test_every_outgoing_document_is_valid_as_ubl_and_cii
    outgoing_documents.each do |name, document|
      ubl_schema = Zugpferd::Model::DocumentTypes.credit_note?(document.type_code) ? :ubl_credit_note : :ubl_invoice
      {
        Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL => [ubl_schema, %i[cen_ubl xrechnung_ubl]],
        Zugpferd::Builder::Target::XRECHNUNG_3_0_CII => [:cii, %i[cen_cii xrechnung_cii]]
      }.each do |target, (schema_key, rule_sets)|
        xml = document.with(target: target).to_xml

        assert_empty schema_validator.validate(xml, schema_key: schema_key), "#{name} for #{target}"
        fatals = schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |error| error.flag == "fatal" }
        assert_empty fatals.map(&:id), "#{name} for #{target}"
      end
    end
  end
end
