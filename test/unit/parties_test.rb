require "test_helper"

class PartiesTest < Minitest::Test
  include Zugpferd::Model
  include SampleInvoice

  def test_the_buyer_has_no_seller_only_terms
    buyer = Buyer.new(name: "Buyer AG")

    refute_respond_to buyer, :tax_registration_identifier, "BT-32"
    refute_respond_to buyer, :legal_form, "BT-33"
    assert_raises(NoMethodError) { Buyer.new(name: "Buyer AG", legal_form: "AG") }
  end

  def test_the_seller_has_several_identifiers_the_buyer_one
    seller = Seller.new(name: "Seller GmbH")
    seller.identifiers << Identifier.new(value: "S-1")
    seller.identifiers << Identifier.new(value: "4000001123452", scheme: "0088")
    buyer = Buyer.new(name: "Buyer AG", identifier: Identifier.new(value: "B-1"))

    assert_equal %w[S-1 4000001123452], seller.identifiers.map(&:value)
    assert_equal "B-1", buyer.identifier.value
  end

  def test_readers_build_the_contact_class_of_each_party
    invoice = build_sample_invoice
    invoice.seller.contact = SellerContact.new(name: "Max Muster")
    invoice.buyer.contact = BuyerContact.new(email: "buyer@example.com")

    { Zugpferd::UBL::Writer => Zugpferd::UBL::Reader, Zugpferd::CII::Writer => Zugpferd::CII::Reader }.each do |writer, reader|
      read = reader.new.read(writer.new.write(invoice))

      assert_instance_of SellerContact, read.seller.contact, reader.name
      assert_equal "Max Muster", read.seller.contact.name, reader.name
      assert_instance_of BuyerContact, read.buyer.contact, reader.name
      assert_equal "buyer@example.com", read.buyer.contact.email, reader.name
    end
  end

  def test_an_identifier_without_scheme
    assert_nil Identifier.new(value: "S-1").scheme
  end
end
