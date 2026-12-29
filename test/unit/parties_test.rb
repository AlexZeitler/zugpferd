require "test_helper"

class PartiesTest < Minitest::Test
  include Zugpferd::Model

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

  def test_an_identifier_without_scheme
    assert_nil Identifier.new(value: "S-1").scheme
  end
end
