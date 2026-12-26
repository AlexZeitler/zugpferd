require "test_helper"

# Allowances (BG-27) and charges (BG-28) of an invoice line, in a UBL
# invoice, a UBL credit note and CII.
class LineAllowanceChargesTest < Minitest::Test
  include XmlHelper
  include SampleInvoice
  include LineDiscountInvoice
  include ModelComparison

  UBL = [Zugpferd::UBL::Writer, Zugpferd::UBL::Reader].freeze
  CII = [Zugpferd::CII::Writer, Zugpferd::CII::Reader].freeze
  CII_LINE = "//ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement"

  # writer, reader, method that builds the document, XPath of the entries,
  # XPath of the indicator in an entry
  SYNTAXES = {
    ubl_invoice: [*UBL, :build_sample_invoice, "//cac:InvoiceLine/cac:AllowanceCharge", "cbc:ChargeIndicator"],
    ubl_credit_note: [*UBL, :build_sample_credit_note, "//cac:CreditNoteLine/cac:AllowanceCharge", "cbc:ChargeIndicator"],
    cii: [*CII, :build_sample_invoice, "#{CII_LINE}/ram:SpecifiedTradeAllowanceCharge", "ram:ChargeIndicator/udt:Indicator"],
  }.freeze

  NAMESPACES = UBL_NS.merge(CII_NS).freeze

  # An allowance as another program may write it, and the element it precedes
  UBL_ENTRY = "<cac:AllowanceCharge><cbc:ChargeIndicator>false</cbc:ChargeIndicator>" \
              "<cbc:AllowanceChargeReason>Discount</cbc:AllowanceChargeReason>" \
              "<cbc:Amount currencyID=\"EUR\">100.00</cbc:Amount></cac:AllowanceCharge>".freeze
  CII_ENTRY = "<ram:SpecifiedTradeAllowanceCharge><ram:ChargeIndicator><udt:Indicator>false</udt:Indicator>" \
              "</ram:ChargeIndicator><ram:ActualAmount>100.00</ram:ActualAmount><ram:Reason>Discount</ram:Reason>" \
              "</ram:SpecifiedTradeAllowanceCharge>".freeze
  FOREIGN = {
    ubl_invoice: [UBL_ENTRY, "<cac:Item>"],
    ubl_credit_note: [UBL_ENTRY, "<cac:Item>"],
    cii: [CII_ENTRY, "<ram:SpecifiedTradeSettlementLineMonetarySummation>"],
  }.freeze

  # A discount of 10.00 within the price (BT-147), and the text it precedes
  PRICE_DISCOUNT = {
    ubl_invoice: [UBL_ENTRY.sub("100.00", "10.00"), "</cac:Price>"],
    ubl_credit_note: [UBL_ENTRY.sub("100.00", "10.00"), "</cac:Price>"],
    cii: ["<ram:GrossPriceProductTradePrice><ram:ChargeAmount>110.00</ram:ChargeAmount>" \
          "#{CII_ENTRY.gsub("Specified", "Applied").sub("100.00", "10.00")}</ram:GrossPriceProductTradePrice>",
          "<ram:NetPriceProductTradePrice>"],
  }.freeze

  SYNTAXES.each do |syntax, (writer, reader, sample, entries, indicator)|
    # XML in, XML out: uses no attribute of the model
    define_method("test_#{syntax}_keeps_a_line_discount_from_reading_to_writing") do
      entry, before = FOREIGN.fetch(syntax)
      xml = writer.new.write(send(sample))
      assert_equal 1, xml.scan(before).size
      written = parse_xml(writer.new.write(reader.new.read(xml.sub(before) { entry + before })))

      assert_equal 1, written.xpath(entries, NAMESPACES).size, "the discount of the line is gone"
      assert_includes written.at_xpath(entries, NAMESPACES).text, "Discount"
    end

    define_method("test_#{syntax}_writes_and_reads_10_x_100_with_10_percent_off") do
      xml = writer.new.write(with_line_discount(send(sample)))
      doc = reader.new.read(xml)
      line = doc.line_items.first

      assert_equal BigDecimal("10"), line.invoiced_quantity
      assert_equal BigDecimal("100"), line.price.amount
      assert_equal BigDecimal("900"), line.line_extension_amount
      assert_equal 1, line.allowance_charges.size
      assert_entry line.allowance_charges.first, charge: false, amount: "100", base: "1000", percent: "10",
                                                 code: "95", reason: "Discount"
      assert_empty doc.allowance_charges
      assert_equal xml, writer.new.write(doc)
    end

    define_method("test_#{syntax}_keeps_an_allowance_and_a_charge_in_their_order") do
      read = reader.new.read(writer.new.write(with_line_discount_and_charge(send(sample))))
      allowance, charge = read.line_items.first.allowance_charges

      assert_entry allowance, charge: false, amount: "100", base: "1000", percent: "10", code: "95", reason: "Discount"
      assert_entry charge, charge: true, amount: "25", base: "1000", percent: "2.5", code: "ABL", reason: "Packaging"
    end

    define_method("test_#{syntax}_reads_and_writes_an_amount_alone") do
      doc = send(sample)
      doc.line_items.first.allowance_charges << line_entry(false, "5.00")
      xml = writer.new.write(doc)

      assert_equal 2, parse_xml(xml).at_xpath(entries, NAMESPACES).element_children.size
      assert_entry reader.new.read(xml).line_items.first.allowance_charges.first,
                   charge: false, amount: "5", base: nil, percent: nil, code: nil, reason: nil
    end

    define_method("test_#{syntax}_keeps_line_and_document_level_apart") do
      doc = with_line_discount(send(sample))
      doc.allowance_charges << Zugpferd::Model::AllowanceCharge.new(
        charge_indicator: true, amount: "7.00", reason: "Freight", tax_category_code: "S", tax_percent: "19"
      )
      read = reader.new.read(writer.new.write(doc))

      assert_equal [BigDecimal("7")], read.allowance_charges.map(&:amount)
      assert_instance_of Zugpferd::Model::AllowanceCharge, read.allowance_charges.first
      assert_equal [BigDecimal("100")], read.line_items.first.allowance_charges.map(&:amount)
      assert_instance_of Zugpferd::Model::LineAllowanceCharge, read.line_items.first.allowance_charges.first
    end

    define_method("test_#{syntax}_keeps_the_entries_of_each_line") do
      doc = send(sample)
      2.times { doc.line_items << send(sample).line_items.first }
      doc.line_items[0].allowance_charges << line_entry(false, "1")
      doc.line_items[2].allowance_charges << line_entry(true, "3") << line_entry(false, "4")
      read = reader.new.read(writer.new.write(doc))

      assert_equal [[1], [], [3, 4]], read.line_items.map { |line| line.allowance_charges.map { |ac| ac.amount.to_i } }
    end

    define_method("test_#{syntax}_writes_nothing_for_a_line_without_entries") do
      xml = writer.new.write(send(sample))

      assert_empty parse_xml(xml).xpath(entries, NAMESPACES)
      assert_equal [], reader.new.read(xml).line_items.first.allowance_charges
    end

    define_method("test_#{syntax}_takes_no_discount_of_the_price_for_one_of_the_line") do
      discount, before = PRICE_DISCOUNT.fetch(syntax)
      xml = writer.new.write(with_line_discount(send(sample)))
      assert_equal 1, xml.scan(before).size
      line = reader.new.read(xml.sub(before) { discount + before }).line_items.first

      assert_equal [BigDecimal("100")], line.allowance_charges.map(&:amount)
      assert_equal BigDecimal("100"), line.price.amount
    end

    define_method("test_#{syntax}_reads_every_notation_of_the_charge_indicator") do
      xml = writer.new.write(with_line_discount(send(sample)))

      { "true" => true, "1" => true, " true\n" => true, "false" => false, "0" => false }.each do |value, charge|
        doc = reader.new.read(replace_text(xml, "#{entries}/#{indicator}", value, NAMESPACES))

        assert_equal [charge], doc.line_items.first.allowance_charges.map(&:charge_indicator), value.inspect
      end
    end

    define_method("test_#{syntax}_names_the_groups_of_the_line_for_a_bad_charge_indicator") do
      xml = writer.new.write(with_line_discount(send(sample)))

      invalid = assert_raises(Zugpferd::InvalidValueError) do
        reader.new.read(replace_text(xml, "#{entries}/#{indicator}", "yes", NAMESPACES))
      end
      missing = assert_raises(Zugpferd::MissingValueError) do
        reader.new.read(remove_element(xml, "#{entries}/#{indicator}", NAMESPACES))
      end

      assert_equal %w[BG-27/BG-28 BG-27/BG-28], [invalid, missing].map(&:business_term)
    end
  end

  def test_ubl_writes_the_entry_in_schema_order
    { build_sample_invoice => "InvoicedQuantity", build_sample_credit_note => "CreditedQuantity" }.each do |doc, quantity|
      line = with_period(with_line_discount(doc))
      entry = parse_xml(Zugpferd::UBL::Writer.new.write(line)).at_xpath("//cac:Item/../cac:AllowanceCharge", UBL_NS)

      assert_equal ["ID", quantity, "LineExtensionAmount", "InvoicePeriod", "DocumentReference",
                    "AllowanceCharge", "Item", "Price"], entry.parent.element_children.map(&:name)
      assert_equal %w[ChargeIndicator AllowanceChargeReasonCode AllowanceChargeReason MultiplierFactorNumeric
                      Amount BaseAmount], entry.element_children.map(&:name)
      assert_equal %w[false 95 Discount 10 100 1000], entry.element_children.map(&:text)
      assert_equal %w[EUR EUR], entry.xpath("*/@currencyID").map(&:text)
    end
  end

  def test_cii_writes_the_entry_in_schema_order
    xml = Zugpferd::CII::Writer.new.write(with_period(with_line_discount(build_sample_invoice)))
    entry = parse_xml(xml).at_xpath("#{CII_LINE}/ram:SpecifiedTradeAllowanceCharge", CII_NS)

    assert_equal %w[ApplicableTradeTax BillingSpecifiedPeriod SpecifiedTradeAllowanceCharge
                    SpecifiedTradeSettlementLineMonetarySummation AdditionalReferencedDocument],
                 entry.parent.element_children.map(&:name)
    assert_equal %w[ChargeIndicator CalculationPercent BasisAmount ActualAmount ReasonCode Reason],
                 entry.element_children.map(&:name)
    assert_equal %w[false 10 1000 100 95 Discount], entry.element_children.map { |e| e.text.strip }
  end

  def test_format_conversion_keeps_the_entries
    invoice = with_line_discount_and_charge(build_sample_invoice)
    from_cii = Zugpferd::CII::Reader.new.read(Zugpferd::CII::Writer.new.write(invoice))
    from_ubl = Zugpferd::UBL::Reader.new.read(Zugpferd::UBL::Writer.new.write(from_cii))

    [from_cii, from_ubl].each do |doc|
      assert_same_model invoice.line_items.first.allowance_charges, doc.line_items.first.allowance_charges
    end
  end

  def test_tells_allowance_and_charge_apart
    assert_predicate line_entry(false, 1), :allowance?
    refute_predicate line_entry(false, 1), :charge?
    assert_predicate line_entry(true, 1), :charge?
    refute_predicate line_entry(true, 1), :allowance?
  end

  # The VAT category of a line is at its item (BT-151)
  def test_takes_no_vat_category
    assert_raises(NoMethodError) do
      Zugpferd::Model::LineAllowanceCharge.new(charge_indicator: false, amount: 1, tax_category_code: "S")
    end
  end

  private

  def line_entry(charge, amount)
    Zugpferd::Model::LineAllowanceCharge.new(charge_indicator: charge, amount: amount)
  end

  def with_period(doc)
    doc.line_items.first.period_start_date = Date.new(2024, 1, 1)
    doc.line_items.first.period_end_date = Date.new(2024, 1, 31)
    doc
  end

  def assert_entry(entry, charge:, amount:, base:, percent:, code:, reason:)
    expected = [charge, BigDecimal(amount), base && BigDecimal(base), percent && BigDecimal(percent), code, reason]

    assert_equal expected, [entry.charge_indicator, entry.amount, entry.base_amount, entry.multiplier_factor,
                            entry.reason_code, entry.reason]
  end
end
