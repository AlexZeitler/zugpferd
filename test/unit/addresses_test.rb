require "test_helper"

# Address line 2 (BT-36/51/76), address line 3 (BT-162/163/165) and the
# country subdivision (BT-39/54/79) of the seller, buyer and deliver to
# addresses.
class AddressesTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include ValidatorHelper

  SYNTAXES = {
    ubl: [Zugpferd::UBL::Writer, Zugpferd::UBL::Reader, :ubl_invoice],
    cii: [Zugpferd::CII::Writer, Zugpferd::CII::Reader, :cii]
  }.freeze

  SYNTAXES.each do |syntax, (writer, reader, schema_key)|
    define_method("test_#{syntax}_reads_and_writes_every_address_line") do
      doc = reader.new.read(writer.new.write(invoice_with_full_addresses))

      {seller: doc.seller.postal_address, buyer: doc.buyer.postal_address,
       deliver_to: doc.delivery.deliver_to_address}.each do |party, address|
        assert_full_address address, party.to_s
      end
    end

    define_method("test_#{syntax}_reads_each_address_into_the_class_of_its_business_group") do
      doc = reader.new.read(writer.new.write(invoice_with_full_addresses))

      assert_instance_of Zugpferd::Model::SellerAddress, doc.seller.postal_address
      assert_instance_of Zugpferd::Model::BuyerAddress, doc.buyer.postal_address
      assert_instance_of Zugpferd::Model::DeliverToAddress, doc.delivery.deliver_to_address
    end

    define_method("test_#{syntax}_leaves_missing_lines_nil") do
      address = reader.new.read(writer.new.write(build_sample_invoice)).seller.postal_address

      assert_equal "Teststr. 1", address.street_name
      assert_nil address.additional_street_name
      assert_nil address.address_line_3
      assert_nil address.country_subdivision
    end

    define_method("test_#{syntax}_output_with_every_address_line_matches_the_xsd") do
      skip "Schemas not available, run bin/setup-schemas" unless Dir.exist?(schemas_path)

      errors = schema_validator.validate(writer.new.write(invoice_with_full_addresses), schema_key:)
      assert_empty errors, errors.map { |e| " #{e}" }.join("\n")
    end
  end

  def test_ubl_writes_address_elements_in_schema_order
    xml = parse_xml(Zugpferd::UBL::Writer.new.write(invoice_with_full_addresses))
    address = xml.at_xpath("//cac:AccountingSupplierParty//cac:PostalAddress", UBL_NS)

    assert_equal %w[StreetName AdditionalStreetName CityName PostalZone CountrySubentity AddressLine Country],
      address.element_children.map(&:name)
    assert_equal "Hinterhaus", xpath_text(address, "cac:AddressLine/cbc:Line")
  end

  def test_cii_writes_address_elements_in_schema_order
    xml = parse_xml(Zugpferd::CII::Writer.new.write(invoice_with_full_addresses))
    address = xml.at_xpath("//ram:SellerTradeParty/ram:PostalTradeAddress", CII_NS)

    assert_equal %w[PostcodeCode LineOne LineTwo LineThree CityName CountryID CountrySubDivisionName],
      address.element_children.map(&:name)
  end

  private

  def full_address(address_class)
    address_class.new(
      country_code: "DE", street_name: "Teststr. 1", additional_street_name: "Aufgang B",
      address_line_3: "Hinterhaus", city_name: "Berlin", postal_zone: "10115",
      country_subdivision: "Berlin"
    )
  end

  def invoice_with_full_addresses
    invoice = build_sample_invoice
    invoice.seller.postal_address = full_address(Zugpferd::Model::SellerAddress)
    invoice.buyer.postal_address = full_address(Zugpferd::Model::BuyerAddress)
    invoice.delivery = Zugpferd::Model::Delivery.new(deliver_to_address: full_address(Zugpferd::Model::DeliverToAddress))
    invoice
  end

  def assert_full_address(address, label)
    refute_nil address, label
    assert_equal "Teststr. 1", address.street_name, label
    assert_equal "Aufgang B", address.additional_street_name, label
    assert_equal "Hinterhaus", address.address_line_3, label
    assert_equal "Berlin", address.city_name, label
    assert_equal "10115", address.postal_zone, label
    assert_equal "Berlin", address.country_subdivision, label
    assert_equal "DE", address.country_code, label
  end
end
