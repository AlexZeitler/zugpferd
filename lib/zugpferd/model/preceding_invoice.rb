require_relative "date_value"
require_relative "serializable"

module Zugpferd
  module Model
    # Reference to a preceding invoice (BG-3).
    class PrecedingInvoice
      include Serializable

      # @return [String] BT-25 Preceding invoice number
      # @return [Date, nil] BT-26 Preceding invoice issue date
      attr_accessor :number
      attr_reader :issue_date

      # @param number [String] BT-25 Preceding invoice number
      # @param rest [Hash] additional attributes set via accessors
      def initialize(number:, **rest)
        @number = number
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def issue_date=(value)
        @issue_date = DateValue.coerce(:issue_date, value)
      end
    end
  end
end
