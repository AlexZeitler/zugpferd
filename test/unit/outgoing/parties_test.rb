require "test_helper"

# The parties, addresses and payment instructions of an outgoing document:
# each applies its rules of EN 16931 where it is created and raises
# BusinessRuleError with the rule.
class OutgoingPartiesTest < Minitest::Test
  Outgoing = Zugpferd::Outgoing

  SELLER_ADDRESS = Outgoing::SellerAddress.new(country_code: "DE", city_name: "Berlin")
  BUYER_ADDRESS = Outgoing::BuyerAddress.new(country_code: "DE", city_name: "Munich")

  # Seller (BR-06, BR-08, BR-CO-26)

  def test_seller_takes_any_of_the_three_identifications
    [
      {identifiers: [Outgoing::Identifier.new(value: "4000001123452", scheme: "0088")]},
      {legal_registration_id: Outgoing::Identifier.new(value: "HRB 12345")},
      {vat_identifier: "DE123456789"}
    ].each do |identification|
      seller = Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, **identification)

      assert_equal "Seller GmbH", seller.name
    end
  end

  # BT-30 and BT-47 are identifiers with an optional scheme (BT-30-1,
  # BT-47-1), as on the payee; a String is refused, not written without one
  def test_legal_registration_identifiers_keep_their_scheme
    identifier = Outgoing::Identifier.new(value: "5923183878011", scheme: "0088")
    seller = Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, legal_registration_id: identifier)
    buyer = Outgoing::Buyer.new(name: "Buyer AG", postal_address: BUYER_ADDRESS, legal_registration_id: identifier)

    assert_equal ["5923183878011", "0088"], seller.to_seller.legal_registration_id.then { |id| [id.value, id.scheme] }
    assert_equal ["5923183878011", "0088"], buyer.to_buyer.legal_registration_id.then { |id| [id.value, id.scheme] }
    assert_raises(ArgumentError) do
      Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, legal_registration_id: "HRB 12345")
    end
    assert_raises(ArgumentError) do
      Outgoing::Buyer.new(name: "Buyer AG", postal_address: BUYER_ADDRESS, legal_registration_id: "FN 123456a")
    end
  end

  def test_the_builders_set_the_legal_registration_identifier_with_its_scheme
    builder = Outgoing::SellerBuilder.new(name: "Seller GmbH")
    builder.postal_address(country_code: "DE")
    builder.legal_registration_id(value: "HRB 12345", scheme: "0204")

    assert_equal Outgoing::Identifier.new(value: "HRB 12345", scheme: "0204"), builder.to_seller.legal_registration_id

    builder = Outgoing::BuyerBuilder.new(name: "Buyer AG")
    builder.postal_address(country_code: "AT")
    builder.legal_registration_id(value: "FN 123456a")

    assert_equal Outgoing::Identifier.new(value: "FN 123456a"), builder.to_buyer.legal_registration_id
  end

  def test_seller_refuses_a_missing_name
    [nil, "", "  "].each do |name|
      error = assert_raises(Zugpferd::BusinessRuleError) do
        Outgoing::Seller.new(name: name, postal_address: SELLER_ADDRESS, vat_identifier: "DE123456789")
      end

      assert_equal ["BR-06"], error.rules
      assert_equal "BT-27", error.business_term
    end
  end

  def test_seller_refuses_a_missing_postal_address
    error = assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::Seller.new(name: "Seller GmbH", postal_address: nil, vat_identifier: "DE123456789")
    end

    assert_equal ["BR-08"], error.rules
  end

  def test_seller_refuses_no_identification
    error = assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, tax_registration_identifier: "123/456")
    end

    assert_equal ["BR-CO-26"], error.rules
    assert_equal "BT-29/BT-30/BT-31", error.business_term
  end

  def test_seller_refuses_the_address_and_contact_of_the_buyer
    assert_raises(ArgumentError) do
      Outgoing::Seller.new(name: "Seller GmbH", postal_address: BUYER_ADDRESS, vat_identifier: "DE123456789")
    end
    assert_raises(ArgumentError) do
      Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, vat_identifier: "DE123456789",
        contact: Outgoing::BuyerContact.new(name: "Buyer"))
    end
  end

  # Buyer (BR-07, BR-10)

  def test_buyer_needs_a_name_and_a_postal_address_only
    buyer = Outgoing::Buyer.new(name: "Buyer AG", postal_address: BUYER_ADDRESS)

    assert_nil buyer.identifier
  end

  def test_buyer_refuses_a_missing_name
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::Buyer.new(name: "", postal_address: BUYER_ADDRESS) }

    assert_equal ["BR-07"], error.rules
    assert_equal "BT-44", error.business_term
  end

  def test_buyer_refuses_a_missing_postal_address
    error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::Buyer.new(name: "Buyer AG", postal_address: nil) }

    assert_equal ["BR-10"], error.rules
  end

  # Addresses (BR-09, BR-11, BR-57)

  def test_each_address_refuses_a_missing_country_code_with_its_rule
    {
      Outgoing::SellerAddress => %w[BR-09 BT-40],
      Outgoing::BuyerAddress => %w[BR-11 BT-55],
      Outgoing::DeliverToAddress => %w[BR-57 BT-80]
    }.each do |address_class, (rule, business_term)|
      [nil, " "].each do |country_code|
        error = assert_raises(Zugpferd::BusinessRuleError) { address_class.new(country_code: country_code) }

        assert_equal [rule], error.rules, address_class.name
        assert_equal business_term, error.business_term
      end
    end
  end

  # Payment instructions (BR-50, BT-87 in BG-18)

  def test_payment_instructions_refuse_account_name_or_provider_without_account
    [{account_name: "Seller GmbH"}, {payment_service_provider_id: "COBADEFFXXX"}].each do |attributes|
      error = assert_raises(Zugpferd::BusinessRuleError) do
        Outgoing::PaymentInstructions.new(payment_means_code: "58", **attributes)
      end

      assert_equal ["BR-50"], error.rules
    end
  end

  # BR-61 and PEPPOL-EN16931-R061; both Schematrons compare the code with
  # normalize-space. R061 is a finding, which the document decides by BT-24
  def test_payment_instructions_refuse_a_credit_transfer_without_account_and_find_a_direct_debit_without_mandate
    ["30", " 58 "].each do |code|
      error = assert_raises(Zugpferd::BusinessRuleError) { Outgoing::PaymentInstructions.new(payment_means_code: code) }

      assert_equal [["BR-61"], "BT-84"], [error.rules, error.business_term], code
    end
    ["49", " 59 "].each do |code|
      findings = Outgoing::PaymentInstructions.new(payment_means_code: code).findings

      assert_equal [["PEPPOL-EN16931-R061", "BT-89"]], findings.map { |finding| [finding.rule, finding.business_term] }, code
    end

    assert_empty Outgoing::PaymentInstructions.new(payment_means_code: "59", mandate_reference: "MANDATE-1",
      debited_account_id: "DE02100100109307118603").findings
    assert Outgoing::PaymentInstructions.new(payment_means_code: "10")
  end

  def test_payment_instructions_refuse_a_card_holder_without_card_number
    error = assert_raises(Zugpferd::BusinessRuleError) do
      Outgoing::PaymentInstructions.new(payment_means_code: "48", card_holder_name: "Max Mustermann")
    end

    assert_empty error.rules
    assert_equal "BT-88", error.business_term
    assert_equal "BT-88: the payment card information (BG-18) has the primary account number (BT-87)", error.message
  end

  def test_payment_instructions_take_complete_groups
    payment = Outgoing::PaymentInstructions.new(
      payment_means_code: "58", account_id: "DE89370400440532013000", account_name: "Seller GmbH",
      payment_service_provider_id: "COBADEFFXXX", card_account_id: "123456******1234", card_holder_name: "Max"
    )

    assert_equal "Seller GmbH", payment.to_payment_instructions.credit_transfers.first.account_name
  end

  # Data classes

  def test_parties_with_the_same_values_are_equal
    first = Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS,
      identifiers: [Outgoing::Identifier.new(value: "1", scheme: "0088")])
    second = Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS.with(city_name: "Berlin"),
      identifiers: [Outgoing::Identifier.new(value: "1", scheme: "0088")])

    assert_equal first, second
    assert first.frozen?
    assert first.identifiers.frozen?
  end

  def test_with_applies_the_rules_of_the_party_again
    seller = Outgoing::Seller.new(name: "Seller GmbH", postal_address: SELLER_ADDRESS, vat_identifier: "DE123456789")

    assert_equal ["BR-CO-26"], assert_raises(Zugpferd::BusinessRuleError) { seller.with(vat_identifier: nil) }.rules
  end
end
