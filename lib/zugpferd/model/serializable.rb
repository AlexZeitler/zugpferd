require "bigdecimal"
require "date"
require "json"
require_relative "../value_formatter"

module Zugpferd
  module Model
    # Turns a model into a Hash or JSON, the same for a document read from UBL
    # and from CII.
    #
    # The attributes are those with a public writer, e.g. +payable_amount=+:
    # every attribute of a model has one, and no other method does. So a new
    # attribute appears here without a change to this module, and a writer
    # keeps its own check, as for the decimals.
    #
    # @example
    #   doc = Zugpferd::CII::Reader.new.read(xml)
    #   doc.to_h[:monetary_totals][:payable_amount]  # => 0.119e3 (BigDecimal)
    #   doc.to_json  # => '{"additional_documents":[],...,"monetary_totals":{...,"payable_amount":"119",...},...}'
    module Serializable
      # @return [Hash{Symbol => Object}] every attribute, also the unset ones
      #   as +nil+, by name. The values are those of the model, e.g.
      #   BigDecimal and Date; models in them are hashes as well
      def to_h
        attribute_names.to_h { |name| [name, Serializable.hash_value(public_send(name))] }
      end

      # The attributes as {#to_h} has them, with values that JSON has a type
      # for. JSON has no decimal, date or binary type, so
      #
      # - an amount, price, quantity or percentage is a String of its digits,
      #   as the UBL and CII writers write it ({ValueFormatter.format_decimal}):
      #   100.50 as "100.5". A JSON number would be read as a binary floating
      #   point number by most parsers, among them JavaScript's and Ruby's
      #   default; RFC 7493 (I-JSON) recommends a String for numbers that
      #   must stay exact
      # - a date is a String in ISO 8601, e.g. "2024-01-15"
      # - an attached document (BT-125) is a String in Base64, see
      #   {AdditionalDocument#as_json}
      #
      # Rails calls this method for +render json:+.
      #
      # @return [Hash{String => Object}]
      def as_json(*)
        attribute_names.to_h { |name| [name.to_s, Serializable.json_value(public_send(name))] }
      end

      # @return [String] {#as_json} as JSON; takes the arguments of
      #   +JSON.generate+, so that +JSON.pretty_generate(doc)+ works
      def to_json(*args)
        as_json.to_json(*args)
      end

      # @api private
      def self.hash_value(value)
        case value
        when Serializable then value.to_h
        when Array then value.map { |element| hash_value(element) }
        else value
        end
      end

      # @api private
      def self.json_value(value)
        case value
        when Serializable then value.as_json
        when Array then value.map { |element| json_value(element) }
        when BigDecimal then ValueFormatter.format_decimal(value)
        when Date then value.iso8601
        else value
        end
      end

      private

      # The attribute names, sorted, so that the keys come in the same order
      # in every Ruby version. Those of a document are in {BillingDocument}
      def attribute_names
        self.class.ancestors
            .take_while { |ancestor| ancestor != Serializable }
            .flat_map { |ancestor| ancestor.public_instance_methods(false).grep(/\A\w+=\z/) }
            .map { |writer| writer.to_s.chomp("=").to_sym }
            .sort
      end
    end
  end
end
