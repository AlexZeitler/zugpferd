require "test_helper"

# The collections of the models: they start as an empty Array and take no
# other value (Model::Collection).
class ModelCollectionsTest < Minitest::Test
  include Zugpferd::Model
  include SampleInvoice

  # Every collection of the models. A new one belongs here, so that the tests
  # below show whether its writer refuses what is no Array
  COLLECTIONS = {
    Invoice => %i[line_items allowance_charges preceding_invoices additional_documents],
    TaxBreakdown => %i[subtotals],
    LineItem => %i[allowance_charges],
    Seller => %i[identifiers],
  }.freeze

  def test_every_collection_starts_empty
    models.each do |model|
      COLLECTIONS.fetch(model.class).each do |attribute|
        assert_equal [], model.public_send(attribute), "#{model.class}##{attribute}"
      end
    end
  end

  def test_every_collection_takes_an_array
    models.each do |model|
      COLLECTIONS.fetch(model.class).each do |attribute|
        list = [Object.new]
        model.public_send(:"#{attribute}=", list)

        assert_same list, model.public_send(attribute), "#{model.class}##{attribute}"
      end
    end
  end

  # Until now a writer kept nil, and the UBL and CII writers raised
  # NoMethodError: undefined method 'each' for nil when they wrote the document
  def test_every_collection_raises_for_nil_and_keeps_its_value
    models.each do |model|
      COLLECTIONS.fetch(model.class).each do |attribute|
        before = model.public_send(attribute)

        error = assert_raises(ArgumentError, "#{model.class}##{attribute}") { model.public_send(:"#{attribute}=", nil) }
        assert_equal "#{attribute} must be an Array, got nil", error.message
        assert_same before, model.public_send(attribute), "#{model.class}##{attribute}"
      end
    end
  end

  # A single line without brackets, or another collection: the writers and
  # Model#to_h expect an Array
  def test_every_collection_raises_for_anything_else_and_keeps_its_value
    line = LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 1)
    others = [line, Set[line], { "1" => line }, [line].each, "lines", 1]

    models.each do |model|
      COLLECTIONS.fetch(model.class).each do |attribute|
        before = model.public_send(attribute)

        others.each do |value|
          error = assert_raises(ArgumentError, "#{model.class}##{attribute} = #{value.class}") do
            model.public_send(:"#{attribute}=", value)
          end
          assert_match(/\A#{attribute} must be an Array, got /, error.message)
        end
        assert_same before, model.public_send(attribute), "#{model.class}##{attribute}"
      end
    end
  end

  def test_error_message_shortens_the_value
    error = assert_raises(ArgumentError) { TaxBreakdown.new(tax_amount: 1, currency_code: "EUR").subtotals = "x" * 1_000 }

    assert_operator error.message.length, :<, 100
  end

  def test_takes_a_subclass_of_array
    list = Class.new(Array).new
    breakdown = TaxBreakdown.new(tax_amount: 1, currency_code: "EUR", subtotals: list)

    assert_same list, breakdown.subtotals
  end

  def test_the_constructor_raises_for_nil
    assert_raises(ArgumentError) { Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15), line_items: nil) }
    assert_raises(ArgumentError) { TaxBreakdown.new(tax_amount: 1, currency_code: "EUR", subtotals: nil) }
    assert_raises(ArgumentError) do
      LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 1, allowance_charges: nil)
    end
    assert_raises(ArgumentError) { Seller.new(name: "Seller GmbH", identifiers: nil) }
  end

  def test_every_document_class_has_the_collections_of_a_document
    [Invoice, CreditNote, CorrectedInvoice, SelfBilledInvoice, PartialInvoice, PrepaymentInvoice].each do |document_class|
      document = document_class.new(number: "RE-1", issue_date: Date.new(2024, 6, 15))

      COLLECTIONS.fetch(Invoice).each do |attribute|
        assert_raises(ArgumentError, "#{document_class}##{attribute}") { document.public_send(:"#{attribute}=", nil) }
      end
    end
  end

  # A document without VAT breakdown is written as before: the CII writer
  # takes doc.tax_breakdown&.subtotals&.each, which is safe now that
  # subtotals is never nil
  def test_cii_writer_writes_a_document_without_vat_breakdown
    invoice = build_sample_invoice
    invoice.tax_breakdown = nil

    xml = Nokogiri::XML(Zugpferd::CII::Writer.new.write(invoice))

    assert_empty xml.xpath("//*[local-name() = 'ApplicableHeaderTradeSettlement']/*[local-name() = 'ApplicableTradeTax']")
  end

  private

  # One of each model with collections, in the order of COLLECTIONS
  def models
    [
      Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15)),
      TaxBreakdown.new(tax_amount: 1, currency_code: "EUR"),
      LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 1),
      Seller.new(name: "Seller GmbH"),
    ]
  end
end
