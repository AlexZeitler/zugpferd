require_relative "date_value"
require_relative "serializable"

module Zugpferd
  module Model
    # Delivery information (BG-13): where and when the goods or services
    # were delivered, and the period invoiced.
    #
    # @example
    #   Delivery.new(
    #     actual_delivery_date: Date.new(2024, 6, 15),
    #     invoicing_period: InvoicingPeriod.new(start_date: "2024-06-01", end_date: "2024-06-30"),
    #     deliver_to_address: DeliverToAddress.new(country_code: "DE", city_name: "Berlin")
    #   )
    class Delivery
      include Serializable

      # @return [String, nil] BT-70 Deliver to party name
      # @return [Identifier, nil] BT-71 Deliver to location identifier, with its scheme (BT-71-1)
      # @return [InvoicingPeriod, nil] BG-14 Invoicing period
      # @return [DeliverToAddress, nil] BG-15 Deliver to address
      attr_accessor :party_name, :location_identifier, :invoicing_period, :deliver_to_address
      # @return [Date, nil] BT-72 Actual delivery date
      attr_reader :actual_delivery_date

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end

      def actual_delivery_date=(value)
        @actual_delivery_date = DateValue.coerce(:actual_delivery_date, value)
      end
    end
  end
end
