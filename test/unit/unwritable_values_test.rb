require "test_helper"

# Values a writer would lose: it raises Zugpferd::UnwritableValueError instead,
# and every way out the message names writes the value.
class UnwritableValuesTest < Minitest::Test
  include SampleInvoice
  include XmlHelper
  include Zugpferd::Model

  WRITERS = {Zugpferd::SyntaxBinding::UBL_2_1 => Zugpferd::UBL::Writer, Zugpferd::SyntaxBinding::CII_D16B => Zugpferd::CII::Writer}.freeze
  READERS = {Zugpferd::SyntaxBinding::UBL_2_1 => Zugpferd::UBL::Reader, Zugpferd::SyntaxBinding::CII_D16B => Zugpferd::CII::Reader}.freeze

  NO_ACCOUNT = "EN 16931 requires the payment account identifier (BT-84) for a credit transfer (BR-50), " \
               "and the document has none".freeze
  NO_CARD = "EN 16931 requires the payment card primary account number (BT-87) " \
            "in the payment card information (BG-18), and the document has none".freeze

  # The value is in the XML or there is no XML, whatever the error is called

  def test_cii_loses_no_preceding_invoice
    assert_not_lost "RE-0002", Zugpferd::SyntaxBinding::CII_D16B, with_two_preceding_invoices(build_sample_invoice)
  end

  def test_ubl_loses_no_due_date_of_a_credit_note
    assert_not_lost "2024-01-25", Zugpferd::SyntaxBinding::UBL_2_1, without_payment_instructions(build_sample_credit_note)
  end

  WRITERS.each_key do |syntax|
    define_method("test_#{syntax.name.downcase}_loses_no_payment_account_name") do
      assert_not_lost "Test Seller Clearing", syntax, without_account(build_sample_invoice, provider: nil)
    end

    define_method("test_#{syntax.name.downcase}_loses_no_payment_card_holder_name") do
      assert_not_lost "Max Muster", syntax, with_card(build_sample_invoice, account: nil)
    end

    define_method("test_#{syntax.name.downcase}_loses_no_payment_service_provider_identifier") do
      assert_not_lost "COBADEFFXXX", syntax, without_account(build_sample_invoice, name: nil)
    end
  end

  # BG-3

  def test_cii_raises_for_several_preceding_invoices
    error = assert_unwritable(Zugpferd::SyntaxBinding::CII_D16B, with_two_preceding_invoices(build_sample_invoice))

    assert_equal "BG-3", error.business_term
    assert_equal "CII has a place for one preceding invoice, and the document has 2", error.limit
    assert_equal ["keep one and name the others in the note (BT-22)", "write UBL"], error.ways_out
    assert_equal "Cannot write BG-3 to CII: CII has a place for one preceding invoice, and the document has 2. " \
                 "Either keep one and name the others in the note (BT-22), or write UBL", error.message
  end

  def test_cii_raises_for_several_preceding_invoices_read_from_ubl
    xml = write(Zugpferd::SyntaxBinding::UBL_2_1, with_two_preceding_invoices(build_sample_invoice))

    assert_equal "BG-3", assert_unwritable(Zugpferd::SyntaxBinding::CII_D16B, read(Zugpferd::SyntaxBinding::UBL_2_1, xml)).business_term
  end

  def test_cii_writes_one_preceding_invoice_and_the_others_in_the_note
    invoice = with_two_preceding_invoices(build_sample_invoice)
    invoice.notes << Zugpferd::Model::InvoiceNote.new(content: "Also corrects #{invoice.preceding_invoices.pop.number}")
    written = roundtrip(Zugpferd::SyntaxBinding::CII_D16B, invoice)

    assert_equal ["RE-0001"], written.preceding_invoices.map(&:number)
    assert_equal ["Also corrects RE-0002"], written.notes.map(&:content)
  end

  def test_ubl_writes_several_preceding_invoices
    written = roundtrip(Zugpferd::SyntaxBinding::UBL_2_1, with_two_preceding_invoices(build_sample_invoice))

    assert_equal %w[RE-0001 RE-0002], written.preceding_invoices.map(&:number)
  end

  # BT-9

  def test_ubl_raises_for_the_due_date_of_a_credit_note_without_payment_instructions
    error = assert_unwritable(Zugpferd::SyntaxBinding::UBL_2_1, without_payment_instructions(build_sample_credit_note))

    assert_equal "BT-9", error.business_term
    assert_equal "a credit note has a place for the due date only in the payment instructions (BG-16), " \
                 "and the document has none", error.limit
    assert_equal ["add payment instructions (BG-16) with a payment means code (BT-81)", "write CII"], error.ways_out
    assert_equal "Cannot write BT-9 to UBL: a credit note has a place for the due date only in the payment " \
                 "instructions (BG-16), and the document has none. Either add payment instructions (BG-16) " \
                 "with a payment means code (BT-81), or write CII", error.message
  end

  # It is the type code that makes a <CreditNote>, not the class
  def test_ubl_raises_for_the_due_date_by_the_type_code
    invoice = without_payment_instructions(build_sample_invoice)
    invoice.type_code = "396"

    assert_equal "BT-9", assert_unwritable(Zugpferd::SyntaxBinding::UBL_2_1, invoice).business_term
  end

  def test_ubl_writes_the_due_date_of_a_credit_note_with_a_payment_means_code
    credit_note = build_sample_credit_note
    credit_note.payment_instructions = PaymentInstructions.new(payment_means_code: "1")

    assert_equal Date.new(2024, 1, 25), roundtrip(Zugpferd::SyntaxBinding::UBL_2_1, credit_note).due_date
  end

  def test_cii_writes_the_due_date_of_a_credit_note_without_payment_instructions
    written = roundtrip(Zugpferd::SyntaxBinding::CII_D16B, without_payment_instructions(build_sample_credit_note))

    assert_instance_of CreditNote, written
    assert_equal Date.new(2024, 1, 25), written.due_date
  end

  def test_ubl_writes_the_due_date_of_an_invoice_without_payment_instructions
    written = roundtrip(Zugpferd::SyntaxBinding::UBL_2_1, without_payment_instructions(build_sample_invoice))

    assert_equal Date.new(2024, 1, 25), written.due_date
  end

  def test_ubl_writes_a_credit_note_without_due_date_and_payment_instructions
    credit_note = without_payment_instructions(build_sample_credit_note)
    credit_note.due_date = nil

    assert_nil roundtrip(Zugpferd::SyntaxBinding::UBL_2_1, credit_note).due_date
  end

  # BT-85 and BT-86

  WRITERS.each_key do |syntax|
    {"BT-85" => {provider: nil}, "BT-86" => {name: nil}, "BT-85 and BT-86" => {}}.each do |business_term, given|
      define_method("test_#{syntax.name.downcase}_raises_for_#{business_term.tr("- ", "_").downcase}_without_an_account") do
        error = assert_unwritable(syntax, without_account(build_sample_invoice, **given))

        assert_equal business_term, error.business_term
        assert_equal NO_ACCOUNT, error.limit
        assert_equal ["add BT-84", "leave #{business_term} out"], error.ways_out
        assert_equal "Cannot write #{business_term} to #{syntax.name}: #{NO_ACCOUNT}. " \
                     "Either add BT-84, or leave #{business_term} out", error.message
      end
    end

    define_method("test_#{syntax.name.downcase}_writes_the_account_name_and_the_provider_with_an_account") do
      invoice = without_account(build_sample_invoice)
      invoice.payment_instructions.credit_transfers.first.account_id = "DE89370400440532013000"
      payment = roundtrip(syntax, invoice).payment_instructions

      assert_equal "DE89370400440532013000", payment.credit_transfers.first.account_id
      assert_equal "Test Seller Clearing", payment.credit_transfers.first.account_name
      assert_equal "COBADEFFXXX", payment.credit_transfers.first.payment_service_provider_id
    end

    define_method("test_#{syntax.name.downcase}_writes_payment_instructions_without_account_name_and_provider") do
      invoice = without_account(build_sample_invoice, name: nil, provider: nil)

      assert_equal "58", roundtrip(syntax, invoice).payment_instructions.payment_means_code
    end
  end

  WRITERS.each_key do |syntax|
    define_method("test_#{syntax.name.downcase}_raises_for_bt_88_without_a_card_number") do
      error = assert_unwritable(syntax, with_card(build_sample_invoice, account: nil))

      assert_equal "BT-88", error.business_term
      assert_equal NO_CARD, error.limit
      assert_equal ["add BT-87", "leave BT-88 out"], error.ways_out
      assert_equal "Cannot write BT-88 to #{syntax.name}: #{NO_CARD}. Either add BT-87, or leave BT-88 out", error.message
    end

    define_method("test_#{syntax.name.downcase}_writes_the_card_holder_name_with_a_card_number") do
      payment = roundtrip(syntax, with_card(build_sample_invoice)).payment_instructions

      assert_equal "1234", payment.payment_card.account_id
      assert_equal "Max Muster", payment.payment_card.holder_name
    end

    define_method("test_#{syntax.name.downcase}_writes_a_card_number_without_holder_name") do
      payment = roundtrip(syntax, with_card(build_sample_invoice, holder: nil)).payment_instructions

      assert_equal "1234", payment.payment_card.account_id
      assert_nil payment.payment_card.holder_name
    end
  end

  def test_the_error_names_the_first_case_found
    invoice = without_account(with_two_preceding_invoices(build_sample_invoice))

    assert_equal "BG-3", assert_unwritable(Zugpferd::SyntaxBinding::CII_D16B, invoice).business_term
  end

  private

  def assert_not_lost(value, syntax, document)
    xml = begin
      write(syntax, document)
    rescue Zugpferd::Error
      nil
    end

    assert xml.nil? || xml.include?(value), "#{value} is gone from the #{syntax} XML"
  end

  def assert_unwritable(syntax, document)
    error = assert_raises(Zugpferd::UnwritableValueError) { write(syntax, document) }
    assert_kind_of Zugpferd::Error, error
    assert_equal syntax, error.syntax
    error
  end

  def with_two_preceding_invoices(document)
    document.preceding_invoices << PrecedingInvoice.new(number: "RE-0001", issue_date: Date.new(2023, 12, 1))
    document.preceding_invoices << PrecedingInvoice.new(number: "RE-0002", issue_date: Date.new(2023, 12, 2))
    document
  end

  def without_payment_instructions(document)
    document.payment_instructions = nil
    document
  end

  def without_account(document, name: "Test Seller Clearing", provider: "COBADEFFXXX")
    payment = document.payment_instructions
    payment.credit_transfers.first.account_id = nil
    payment.credit_transfers.first.account_name = name
    payment.credit_transfers.first.payment_service_provider_id = provider
    document
  end

  def with_card(document, account: "1234", holder: "Max Muster")
    payment = document.payment_instructions
    payment.payment_means_code = "48"
    payment.payment_card = PaymentCard.new(account_id: account, holder_name: holder)
    document
  end

  def write(syntax, document) = WRITERS.fetch(syntax).new.write(document)

  def read(syntax, xml) = READERS.fetch(syntax).new.read(xml)

  def roundtrip(syntax, document) = read(syntax, write(syntax, document))
end
