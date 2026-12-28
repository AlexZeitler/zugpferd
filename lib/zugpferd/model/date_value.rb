require "date"
require_relative "../value_parser"

module Zugpferd
  module Model
    # Converts what is assigned to a date attribute of a model, so that a model
    # holds no other date values than +Date+.
    module DateValue
      extend ValueParser

      # A +Date+ is kept as it is. A +Time+ or +DateTime+ (or another object
      # responding to +to_date+, such as +ActiveSupport::TimeWithZone+) is taken
      # as its calendar day in its own time zone.
      #
      # A +String+ is read as the UBL reader reads +xsd:date+
      # ({ValueParser::XSD_DATE}): four-digit non-zero year +YYYY-MM-DD+ in the
      # Gregorian calendar with an optional time zone (checked and dropped).
      #
      # @param name [Symbol] the attribute, for the error message
      # @param value [Date, Time, DateTime, String, #to_date, nil]
      # @param required [Boolean] whether +nil+ raises
      # @return [Date, nil] +nil+ for +nil+
      # @raise [ArgumentError] if +value+ is no valid date
      def self.coerce(name, value, required: false)
        return nil if value.nil? && !required

        date = case value
               when ::DateTime then value.to_date
               when ::Date then value.instance_of?(::Date) ? value : ::Date.new(value.year, value.month, value.day, value.start)
               when ::Time then value.to_date
               when ::String then parse(value)
               else convert_to_date(value)
               end
        return date if date.instance_of?(::Date)

        raise ArgumentError, "#{name} must be a date, got #{InvalidValueError.shorten(value.inspect)}"
      end

      # @return [Date, nil] +nil+ if +text+ is not an +xsd:date+ (also for invalid UTF-8)
      def self.parse(text)
        parse_xsd_date(text, nil)
      rescue InvalidValueError, ArgumentError, EncodingError
        nil
      end
      private_class_method :parse

      def self.convert_to_date(value)
        return nil unless value.respond_to?(:to_date)

        converted = value.to_date
        converted if converted.instance_of?(::Date)
      rescue ArgumentError
        nil
      end
      private_class_method :convert_to_date
    end
  end
end
