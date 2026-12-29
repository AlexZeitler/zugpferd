require_relative "date_value"
require_relative "serializable"

module Zugpferd
  module Model
    # Invoicing period (BG-14), also called the delivery period: the period
    # the invoice covers. A subgroup of the delivery information (BG-13).
    class InvoicingPeriod
      include Serializable

      # @return [Date, nil] BT-73 Invoicing period start date
      # @return [Date, nil] BT-74 Invoicing period end date
      attr_reader :start_date, :end_date

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end

      def start_date=(value)
        @start_date = DateValue.coerce(:start_date, value)
      end

      def end_date=(value)
        @end_date = DateValue.coerce(:end_date, value)
      end
    end
  end
end
