require "test_helper"

class UBLRoundtripTest < Minitest::Test
  include ValidatorHelper

  SKIP_UBL = {}.freeze

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  testsuite_path = ENV.fetch(
    "XRECHNUNG_TESTSUITE_PATH",
    File.expand_path("../../vendor/testsuite", __dir__)
  )
  fixtures = Dir.glob(File.join(testsuite_path,
    "src/test/business-cases/standard/*_ubl.xml")).sort

  fixtures.each do |fixture|
    name = File.basename(fixture, ".xml")
    define_method("test_roundtrip_#{name}") do
      if SKIP_UBL[name]
        skip "Missing optional fields: #{SKIP_UBL[name]}"
      end

      xml = File.read(fixture)
      invoice = Zugpferd::UBL::Reader.new.read(xml)
      output = Zugpferd::UBL::Writer.new.write(invoice)
      errors = schematron_validator.validate_all(output,
        rule_sets: [:cen_ubl, :xrechnung_ubl])
      fatals = errors.select { |e| e.flag == "fatal" }

      assert_empty fatals,
        "#{name} roundtrip failed:\n" +
        fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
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

      assert_equal BigDecimal("0"), invoice.tax_breakdown.tax_amount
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
    payment = invoice.payment_instructions
    assert_equal "DE79000000001234567890", payment.account_id

    again = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice)).payment_instructions
    assert_equal ["DE79000000001234567890", payment.account_name, payment.payment_service_provider_id],
      [again.account_id, again.account_name, again.payment_service_provider_id]
  end
end

class CIIRoundtripTest < Minitest::Test
  include ValidatorHelper

  SKIP_CII = {}.freeze

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  testsuite_path = ENV.fetch(
    "XRECHNUNG_TESTSUITE_PATH",
    File.expand_path("../../vendor/testsuite", __dir__)
  )
  fixtures = Dir.glob(File.join(testsuite_path,
    "src/test/business-cases/standard/*_uncefact.xml")).sort

  fixtures.each do |fixture|
    name = File.basename(fixture, ".xml")
    define_method("test_roundtrip_#{name}") do
      if SKIP_CII[name]
        skip "Missing optional fields: #{SKIP_CII[name]}"
      end

      xml = File.read(fixture)
      invoice = Zugpferd::CII::Reader.new.read(xml)
      output = Zugpferd::CII::Writer.new.write(invoice)
      errors = schematron_validator.validate_all(output,
        rule_sets: [:cen_cii, :xrechnung_cii])
      fatals = errors.select { |e| e.flag == "fatal" }

      assert_empty fatals,
        "#{name} roundtrip failed:\n" +
        fatals.map { |e| "  [#{e.id}] #{e.text}" }.join("\n")
    end
  end
end
