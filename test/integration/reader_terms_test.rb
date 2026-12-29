require "test_helper"

# The business terms the readers dropped until #91, #92, #94 and #103 to #110,
# and the schemes of the legal registration identifiers (BT-30-1, BT-47-1),
# read from the XRechnung test suite. Each file has a UBL and a CII twin with
# the same values, so every test runs on both. The roundtrip tests show that
# the writers keep them.
class ReaderTermsTest < Minitest::Test
  include ValidatorHelper

  READERS = {"ubl" => Zugpferd::UBL::Reader, "uncefact" => Zugpferd::CII::Reader}.freeze

  def setup
    skip "Testsuite not available" unless testsuite_available?
  end

  READERS.each do |suffix, reader|
    define_method("test_#{suffix}_reads_the_notes_with_their_subject_code") do
      notes = read(reader, "01.01", suffix).notes

      assert_equal [["AAC", "Invoice Note Description"], ["AAC", "Invoice Note Description 2"]],
        notes.map { |note| [note.subject_code, note.content] }
    end

    define_method("test_#{suffix}_reads_the_vat_point_date_and_its_code") do
      assert_equal Date.new(2018, 4, 13), read(reader, "01.01", suffix).tax_point_date
      # "5" in CII, "3" in UBL: the code of UNTDID 2005 either way
      assert_equal "3", read(reader, "01.02", suffix).tax_point_date_code
    end

    define_method("test_#{suffix}_reads_the_document_references") do
      document = read(reader, "01.01", suffix)

      assert_equal "RAR123456789", document.receiving_advice_reference
      assert_equal "DAR123456789", document.despatch_advice_reference
      assert_equal "ANG987654321", document.tender_or_lot_reference
      assert_equal "OK987654321", document.invoiced_object_identifier.value
    end

    define_method("test_#{suffix}_reads_the_payee") do
      payee = read(reader, "01.02", suffix).payee

      assert_equal "[Payee name]", payee.name
      assert_equal ["74", "0088"], [payee.identifier.value, payee.identifier.scheme]
    end

    define_method("test_#{suffix}_reads_the_seller_tax_representative") do
      representative = read(reader, "01.01", suffix).seller_tax_representative
      address = representative.postal_address

      assert_equal "[Seller tax representative name]", representative.name
      assert_equal "DE124567", representative.vat_identifier
      assert_instance_of Zugpferd::Model::SellerTaxRepresentativeAddress, address
      assert_equal ["[Seller tax representative address line 3]", "12345", "Bayern", "DE"],
        [address.address_line_3, address.postal_zone, address.country_subdivision, address.country_code]
    end

    define_method("test_#{suffix}_reads_the_delivery") do
      delivery = read(reader, "01.02", suffix).delivery

      assert_equal "[Deliver to party name]", delivery.party_name
      assert_equal ["68", "0088"], [delivery.location_identifier.value, delivery.location_identifier.scheme]
      assert_equal Date.new(2018, 4, 13), delivery.actual_delivery_date
      assert_equal [Date.new(2018, 4, 13)] * 2,
        [delivery.invoicing_period.start_date, delivery.invoicing_period.end_date]
      assert_equal "[Deliver to city]", delivery.deliver_to_address.city_name
    end

    define_method("test_#{suffix}_reads_the_payment_means_text_and_every_credit_transfer") do
      payment = read(reader, "01.01", suffix).payment_instructions

      assert_equal "[Payment means text]", payment.payment_means_text
      assert_equal [["DE79000000001234567890", "[Payment account name]"], ["DE16000000002345678901", "[Payment account name 2]"]],
        payment.credit_transfers.map { |transfer| [transfer.account_id, transfer.account_name] }
    end

    define_method("test_#{suffix}_reads_the_line_references_and_the_gross_price") do
      line = read(reader, "01.01", suffix).line_items.first

      assert_equal "6171175.1", line.purchase_order_line_reference
      assert_equal "Konto 1", line.buyer_accounting_reference
      assert_equal [BigDecimal("168.125"), BigDecimal(10)], [line.price.gross_amount, line.price.discount_amount]
    end

    define_method("test_#{suffix}_reads_the_item_identifiers_classifications_origin_and_attributes") do
      item = read(reader, "01.01", suffix).line_items.first.item

      assert_equal "5034", item.buyers_identifier
      assert_equal ["123456789", "0088"], [item.standard_identifier.value, item.standard_identifier.scheme]
      assert_equal [%w[0721-880X IB 88], %w[0721-880XYZ IB 88]],
        item.classifications.map { |classification| [classification.value, classification.scheme, classification.scheme_version] }
      assert_equal "DE", item.origin_country_code
      assert_equal [["[Description]", "[Value]"], ["[Description 2]", "[Value 2]"]],
        item.item_attributes.map { |attribute| [attribute.name, attribute.value] }
    end
  end

  # The UBL twin of this file has no payee legal registration identifier
  def test_cii_reads_the_payee_legal_registration_identifier_with_its_scheme
    identifier = read(Zugpferd::CII::Reader, "01.01", "uncefact").payee.legal_registration_id

    assert_equal ["90000000-03083-72", "0204"], [identifier.value, identifier.scheme]
  end

  READERS.each do |suffix, reader|
    define_method("test_#{suffix}_reads_the_legal_registration_identifiers_with_their_scheme") do
      document = read_business_case(reader, "02.01a", suffix)

      assert_equal ["5923183878011", "0088"], document.seller.legal_registration_id.then { |id| [id.value, id.scheme] }
      assert_equal ["90000000-03083-72", "0204"], document.buyer.legal_registration_id.then { |id| [id.value, id.scheme] }
    end

    define_method("test_#{suffix}_reads_the_payment_card") do
      card = read(reader, "01.03", suffix).payment_instructions.payment_card

      assert_equal ["6789", "[Name Cardholder]"], [card.account_id, card.holder_name]
    end

    define_method("test_#{suffix}_reads_the_direct_debit") do
      debit = read_business_case(reader, "03.01a", suffix).payment_instructions.direct_debit

      assert_equal "[Mandate reference identifier]", debit.mandate_reference
      assert_equal "[Bank assigned creditor identifier]", debit.creditor_reference_id
      assert_equal "DE79000000001234567890", debit.debited_account_id
    end
  end

  # UBL requires the card network, which is no term of EN 16931
  def test_ubl_reads_the_card_network
    card = read(Zugpferd::UBL::Reader, "01.03", "ubl").payment_instructions.payment_card

    assert_equal "mapped-from-cii", card.network_id
  end

  private

  def read(reader, number, suffix)
    reader.new.read(File.read(File.join(testsuite_path, "src/test/technical-cases/cius/#{number}_comprehensive_test_#{suffix}.xml")))
  end

  def read_business_case(reader, number, suffix)
    reader.new.read(File.read(File.join(testsuite_path, "src/test/business-cases/standard/#{number}-INVOICE_#{suffix}.xml")))
  end
end
