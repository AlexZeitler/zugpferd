require "test_helper"
require "date"

class ModelDatesTest < Minitest::Test
  include Zugpferd::Model

  DATES = {
    Invoice => %i[issue_date due_date tax_point_date],
    Delivery => %i[actual_delivery_date],
    InvoicingPeriod => %i[start_date end_date],
    LineItem => %i[period_start_date period_end_date],
    PrecedingInvoice => %i[issue_date]
  }.freeze

  REQUIRED = {
    Invoice => %i[issue_date]
  }.freeze

  def test_converts_what_the_constructor_gets
    time = Time.new(2024, 6, 15, 23, 30, 0, "+02:00")
    invoice = Invoice.new(
      number: "RE-1",
      issue_date: "2024-06-15",
      due_date: time,
      tax_point_date: time.to_datetime,
      delivery: Delivery.new(
        actual_delivery_date: time.to_datetime,
        invoicing_period: InvoicingPeriod.new(start_date: " 2024-06-01\n", end_date: "2024-06-30+02:00")
      )
    )

    assert_equal Date.new(2024, 6, 15), invoice.issue_date
    assert_instance_of Date, invoice.issue_date
    assert_equal Date.new(2024, 6, 15), invoice.due_date
    assert_instance_of Date, invoice.due_date
    assert_equal Date.new(2024, 6, 15), invoice.tax_point_date
    assert_equal Date.new(2024, 6, 15), invoice.delivery.actual_delivery_date
    assert_instance_of Date, invoice.delivery.actual_delivery_date
    assert_equal Date.new(2024, 6, 1), invoice.delivery.invoicing_period.start_date
    assert_equal Date.new(2024, 6, 30), invoice.delivery.invoicing_period.end_date
  end

  def test_converts_what_a_writer_gets
    invoice = Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 1))
    invoice.issue_date = "2024-06-15"
    invoice.due_date = Time.new(2024, 7, 1, 0, 30, 0, "+02:00")

    assert_equal Date.new(2024, 6, 15), invoice.issue_date
    assert_instance_of Date, invoice.issue_date
    assert_equal Date.new(2024, 7, 1), invoice.due_date
    assert_instance_of Date, invoice.due_date
  end

  def test_keeps_day_in_the_timestamps_own_time_zone
    berlin = Time.new(2024, 6, 15, 0, 30, 0, "+02:00")
    utc = Time.utc(2024, 6, 14, 22, 30, 0)

    assert_equal Date.new(2024, 6, 15), Invoice.new(number: "RE-1", issue_date: berlin).issue_date
    assert_equal Date.new(2024, 6, 14), Invoice.new(number: "RE-1", issue_date: utc).issue_date
    assert_equal Date.new(2024, 6, 15), Invoice.new(number: "RE-1", issue_date: berlin.to_datetime).issue_date
    assert_equal Date.new(2024, 6, 14), Invoice.new(number: "RE-1", issue_date: utc.to_datetime).issue_date
  end

  def test_converts_value_objects_responding_to_to_date
    zone_time = Struct.new(:day) do
      def to_date
        day
      end
    end.new(Date.new(2024, 6, 15))

    invoice = Invoice.new(number: "RE-1", issue_date: zone_time)

    assert_equal Date.new(2024, 6, 15), invoice.issue_date
    assert_instance_of Date, invoice.issue_date
  end

  def test_converts_date_subclass_to_plain_date
    subclass = Class.new(Date)
    invoice = Invoice.new(number: "RE-1", issue_date: subclass.new(2024, 6, 15))

    assert_equal Date.new(2024, 6, 15), invoice.issue_date
    assert_instance_of Date, invoice.issue_date
  end

  def test_reads_dates_before_1582_in_gregorian_calendar
    invoice = Invoice.new(number: "RE-1", issue_date: "1582-10-10")

    assert_equal Date.new(1582, 10, 10, Date::GREGORIAN), invoice.issue_date
  end

  def test_rejects_invalid_dates
    invalid_utf8 = (+"\xFF").force_encoding(Encoding::UTF_8)
    bad_to_date = Struct.new(:value) do
      def to_date
        value
      end
    end.new("not a date")

    [
      "15.06.2024",
      "20240615",
      "2024-02-30",
      "0000-01-01",
      "2024-06-15T12:00:00Z",
      "",
      "not a date",
      invalid_utf8,
      20_240_615,
      true,
      Object.new,
      bad_to_date
    ].each do |value|
      error = assert_raises(ArgumentError, "expected ArgumentError for #{value.inspect}") do
        Invoice.new(number: "RE-1", issue_date: value)
      end

      assert_includes error.message, "issue_date"
    end
  end

  def test_shortens_long_invalid_value_in_error_message
    long = "x" * 1000
    error = assert_raises(ArgumentError) { Invoice.new(number: "RE-1", issue_date: long) }

    assert_operator error.message.length, :<, 100
  end

  def test_every_date_attribute_converts_rejects_and_handles_nil
    models.each do |model|
      required = REQUIRED.fetch(model.class, [])
      DATES.fetch(model.class).each do |attribute|
        model.public_send(:"#{attribute}=", "2024-06-15")
        assert_equal Date.new(2024, 6, 15), model.public_send(attribute), "#{model.class}##{attribute} from String"
        assert_instance_of Date, model.public_send(attribute), "#{model.class}##{attribute} class from String"

        model.public_send(:"#{attribute}=", Time.new(2024, 6, 16, 12, 0, 0, "+02:00"))
        assert_equal Date.new(2024, 6, 16), model.public_send(attribute), "#{model.class}##{attribute} from Time"
        assert_instance_of Date, model.public_send(attribute), "#{model.class}##{attribute} class from Time"

        model.public_send(:"#{attribute}=", DateTime.new(2024, 6, 17, 12, 0, 0, "+02:00"))
        assert_equal Date.new(2024, 6, 17), model.public_send(attribute), "#{model.class}##{attribute} from DateTime"
        assert_instance_of Date, model.public_send(attribute), "#{model.class}##{attribute} class from DateTime"

        error = assert_raises(ArgumentError, "#{model.class}##{attribute} invalid") do
          model.public_send(:"#{attribute}=", "15.06.2024")
        end
        assert_includes error.message, attribute.to_s

        if required.include?(attribute)
          assert_raises(ArgumentError, "#{model.class}##{attribute} nil") { model.public_send(:"#{attribute}=", nil) }
        else
          model.public_send(:"#{attribute}=", nil)
          assert_nil model.public_send(attribute), "#{model.class}##{attribute} nil"
        end
      end
    end
  end

  def test_required_issue_date_rejects_nil_in_constructor
    assert_raises(ArgumentError) { Invoice.new(number: "RE-1", issue_date: nil) }
    assert_raises(ArgumentError) { CreditNote.new(number: "GS-1", issue_date: nil) }
  end

  # Before this change, a String date passed to a model worked in UBL::Writer
  # (unchecked) and raised NoMethodError in CII::Writer.
  def test_both_writers_write_iso_string_and_time_dates_consistently
    invoice = Invoice.new(
      number: "RE-1",
      issue_date: "2024-06-15",
      due_date: Time.new(2024, 6, 29, 23, 30, 0, "+02:00"),
      delivery: Delivery.new(
        actual_delivery_date: DateTime.new(2024, 6, 10, 8, 0, 0, "+02:00"),
        invoicing_period: InvoicingPeriod.new(start_date: "2024-06-01", end_date: "2024-06-30")
      )
    )
    invoice.preceding_invoices << PrecedingInvoice.new(number: "RE-0", issue_date: "2024-05-01")
    invoice.line_items << LineItem.new(
      id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 10,
      period_start_date: "2024-06-01", period_end_date: "2024-06-30"
    )

    ubl_doc = Nokogiri::XML(Zugpferd::UBL::Writer.new.write(invoice))
    assert_equal "2024-06-15", ubl_doc.at_xpath("//*[local-name() = 'IssueDate']").text
    assert_equal "2024-06-29", ubl_doc.at_xpath("//*[local-name() = 'DueDate']").text
    assert_equal "2024-06-10", ubl_doc.at_xpath("//*[local-name() = 'ActualDeliveryDate']").text

    cii_doc = Nokogiri::XML(Zugpferd::CII::Writer.new.write(invoice))
    assert_equal "20240615", cii_doc.at_xpath("//*[local-name() = 'IssueDateTime']/*[local-name() = 'DateTimeString']").text
    assert_equal "20240629", cii_doc.at_xpath("//*[local-name() = 'DueDateDateTime']/*[local-name() = 'DateTimeString']").text
    assert_equal "20240610", cii_doc.at_xpath("//*[local-name() = 'OccurrenceDateTime']/*[local-name() = 'DateTimeString']").text
  end

  private

  def models
    [
      Invoice.new(number: "RE-1", issue_date: Date.new(2024, 6, 15)),
      LineItem.new(id: "1", invoiced_quantity: 1, unit_code: "C62", line_extension_amount: 1),
      PrecedingInvoice.new(number: "RE-0")
    ]
  end
end
