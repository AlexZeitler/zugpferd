require "test_helper"

# Reads every file of the XRechnung test suite that is an EN 16931 invoice,
# writes it in the same syntax and checks that nothing got lost: the output
# is valid against the XSD, the writers add no fatal Schematron error the
# file did not have, the model read again from the output is the same, and
# every element of the file with a value, and every attribute, is in the
# output as often as in the file, but the KNOWN_GAPS. The files of
# business-cases/extension use the extension of XRechnung, which the readers
# do not read (see the reading guide), and are left out.
module LosslessRoundtrip
  FIXTURE_DIRECTORIES = %w[business-cases/standard technical-cases/cius technical-cases/cvd].freeze

  # Element paths with a value that a roundtrip writes elsewhere or leaves
  # out, with their attributes, by syntax, each with the reason. The
  # business term is kept in every case, as the comparison of the models
  # shows, unless it is no term of EN 16931
  KNOWN_GAPS = {
    "UBL" => {
      "AccountingSupplierParty/Party/PartyIdentification/ID[SEPA]" =>
        "the creditor identifier (BT-90) is written at the payee where there is one"
    },
    "CII" => {
      "SupplyChainTradeTransaction/ApplicableHeaderTradeAgreement/SellerTradeParty/DefinedTradeContact/DepartmentName" =>
        "the contact point (BT-41) is written as ram:PersonName",
      "SupplyChainTradeTransaction/ApplicableHeaderTradeAgreement/BuyerTradeParty/DefinedTradeContact/DepartmentName" =>
        "the contact point (BT-56) is written as ram:PersonName",
      "SupplyChainTradeTransaction/ApplicableHeaderTradeSettlement/SpecifiedTradeSettlementPaymentMeans/" \
      "PayeePartyCreditorFinancialAccount/ProprietaryID" =>
        "an account (BT-84) in the form of an IBAN is written as ram:IBANID",
      "SupplyChainTradeTransaction/IncludedSupplyChainTradeLineItem/SpecifiedLineTradeAgreement/" \
      "GrossPriceProductTradePrice/BasisQuantity" =>
        "the price base quantity (BT-149) is written at the net price, the one place EN 16931 has",
      "SupplyChainTradeTransaction/IncludedSupplyChainTradeLineItem/SpecifiedLineTradeSettlement/" \
      "ApplicableTradeTax/ExemptionReason" =>
        "no term of EN 16931: an exemption reason belongs to the VAT breakdown (CII-DT-098)"
    }
  }.freeze

  def self.fixtures(suffix)
    FIXTURE_DIRECTORIES.flat_map { |directory| Dir.glob(File.join(TESTSUITE_PATH, "src/test", directory, "*#{suffix}")) }.sort
  end

  private

  def assert_lossless_roundtrip(fixture, syntax, reader, writer, rule_sets)
    xml = File.read(fixture)
    document = reader.new.read(xml)
    output = writer.new.write(document)

    assert_empty schema_validator.validate(output, schema_key: schema_key(syntax, output))
    assert_no_new_fatals(xml, output, rule_sets)
    assert_equal document.to_h, reader.new.read(output).to_h, "the model read from the output differs"
    assert_no_lost_elements(xml, output, syntax)
  end

  def schema_key(syntax, output)
    return :cii if syntax == "CII"

    (Nokogiri::XML(output).root.name == "CreditNote") ? :ubl_credit_note : :ubl_invoice
  end

  def assert_no_new_fatals(xml, output, rule_sets)
    before = fatal_ids(xml, rule_sets)
    added = schematron_validator.validate_all(output, rule_sets: rule_sets)
      .select { |error| error.flag == "fatal" && !before.include?(error.id) }

    assert_empty added, added.map { |error| "  [#{error.id}] #{error.text}" }.join("\n")
  end

  def fatal_ids(xml, rule_sets)
    schematron_validator.validate_all(xml, rule_sets: rule_sets).select { |error| error.flag == "fatal" }.map(&:id)
  end

  def assert_no_lost_elements(xml, output, syntax)
    written = element_paths(output)
    lost = element_paths(xml).select { |path, count| written.fetch(path, 0) < count }
    # A known gap covers the attributes of its element too
    lost = lost.reject { |path, _count| KNOWN_GAPS.fetch(syntax).key?(path.sub(%r{/@[^/]+\z}, "")) }

    assert_empty lost, "elements the output has fewer of: #{lost.keys.join(", ")}"
  end

  # Path below the root of every element that has no child elements, and of
  # each of its attributes, and how often it occurs; an identifier with the
  # scheme SEPA is marked
  def element_paths(xml)
    Nokogiri::XML(xml).xpath("/*//*[not(*)]").flat_map do |element|
      names = element.ancestors.reverse.drop(2).map(&:name) << element.name
      names[-1] += "[SEPA]" if element["schemeID"] == "SEPA"
      path = names.join("/")
      [path] + element.attribute_nodes.map { |attribute| "#{path}/@#{attribute.name}" }
    end.tally
  end
end

class UBLRoundtripTest < Minitest::Test
  include ValidatorHelper
  include LosslessRoundtrip

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  LosslessRoundtrip.fixtures("_ubl.xml").each do |fixture|
    define_method("test_roundtrip_#{File.basename(fixture, ".xml")}") do
      assert_lossless_roundtrip(fixture, "UBL", Zugpferd::UBL::Reader, Zugpferd::UBL::Writer, %i[cen_ubl xrechnung_ubl])
    end
  end
end

class CIIRoundtripTest < Minitest::Test
  include ValidatorHelper
  include LosslessRoundtrip

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  LosslessRoundtrip.fixtures("_uncefact.xml").each do |fixture|
    define_method("test_roundtrip_#{File.basename(fixture, ".xml")}") do
      assert_lossless_roundtrip(fixture, "CII", Zugpferd::CII::Reader, Zugpferd::CII::Writer, %i[cen_cii xrechnung_cii])
    end
  end
end

class UBLCreditNoteRoundtripTest < Minitest::Test
  include ValidatorHelper

  FIXTURE = File.expand_path(
    "../../vendor/schemas/schematron/cen/ubl/examples/ubl-tc434-creditnote1.xml", __dir__
  )

  def setup
    skip "Credit note fixture not available" unless File.exist?(FIXTURE)
  end

  def test_roundtrip_credit_note
    xml = File.read(FIXTURE)
    invoice = Zugpferd::UBL::Reader.new.read(xml)

    assert_instance_of Zugpferd::Model::CreditNote, invoice
    assert_equal "381", invoice.type_code
    assert_equal "018304 / 28865", invoice.number

    output = Zugpferd::UBL::Writer.new.write(invoice)

    doc = Nokogiri::XML(output)
    assert_equal "CreditNote", doc.root.name
    assert_equal "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
      doc.root.namespace.href

    errors = schematron_validator.validate(output, rule_set: :cen_ubl)
    fatals = errors.select { |e| e.flag == "fatal" }

    assert_empty fatals,
      "Credit note roundtrip failed:\n" +
        fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
  end
end

class CIIMissingTaxTotalRoundtripTest < Minitest::Test
  include ValidatorHelper

  EXAMPLES_PATH = File.expand_path("../../vendor/schemas/schematron/cen/cii/examples", __dir__)

  %w[CII_example7 XRechnung-O].each do |name|
    define_method("test_roundtrip_#{name.tr("-", "_")}") do
      fixture = File.join(EXAMPLES_PATH, "#{name}.xml")
      skip "CEN example not available" unless File.exist?(fixture)

      invoice = Zugpferd::CII::Reader.new.read(File.read(fixture))

      assert_equal BigDecimal(0), invoice.tax_breakdown.tax_amount
      assert_equal invoice.currency_code, invoice.tax_breakdown.currency_code

      assert_no_fatals Zugpferd::CII::Writer.new.write(invoice), :cen_cii
      assert_no_fatals Zugpferd::UBL::Writer.new.write(invoice), :cen_ubl
    end
  end

  private

  def assert_no_fatals(xml, rule_set)
    fatals = schematron_validator.validate(xml, rule_set: rule_set).select { |e| e.flag == "fatal" }

    assert_empty fatals, fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
  end
end

class CIIProprietaryAccountRoundtripTest < Minitest::Test
  include ValidatorHelper

  # Its payment account identifier (BT-84) is in ram:ProprietaryID
  def test_the_payment_account_is_read_and_written
    path = Dir.glob(File.join(testsuite_path, "**/01.02_comprehensive_test_uncefact.xml")).first
    skip "Testsuite not available" unless path

    invoice = Zugpferd::CII::Reader.new.read(File.read(path))
    transfers = invoice.payment_instructions.credit_transfers
    assert_equal "DE79000000001234567890", transfers.first.account_id

    again = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).payment_instructions
    assert_equal transfers.map(&:to_h), again.credit_transfers.map(&:to_h)
  end
end
