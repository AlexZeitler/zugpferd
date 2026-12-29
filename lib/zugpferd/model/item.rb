require_relative "collection"
require_relative "decimal"
require_relative "serializable"

module Zugpferd
  module Model
    # Item information (BG-31).
    #
    # @example
    #   item = Item.new(name: "Screws", standard_identifier: Identifier.new(value: "4012345000016", scheme: "0160"))
    #   item.classifications << Identifier.new(value: "31161500", scheme: "STI", scheme_version: "UNSPSC 26")
    #   item.item_attributes << ItemAttribute.new(name: "Material", value: "Steel")
    class Item
      include Serializable

      # @return [String] BT-153 Item name
      # @return [String, nil] BT-154 Item description
      # @return [String, nil] BT-155 Item Seller's identifier
      # @return [String, nil] BT-156 Item Buyer's identifier
      # @return [Identifier, nil] BT-157 Item standard identifier, with its scheme (BT-157-1)
      # @return [String, nil] BT-159 Item country of origin (ISO 3166-1 alpha-2)
      # @return [String, nil] BT-151 Invoiced item VAT category code
      attr_accessor :name, :description, :sellers_identifier, :buyers_identifier,
        :standard_identifier, :origin_country_code, :tax_category
      # @return [BigDecimal, nil] BT-152 Invoiced item VAT rate
      attr_reader :tax_percent
      # @return [Array<Identifier>] BT-158 Item classification identifiers, each
      #   with its scheme (BT-158-1) and scheme version (BT-158-2)
      # @return [Array<ItemAttribute>] BG-32 Item attributes. Not +attributes+,
      #   which frameworks such as ActiveModel use themselves
      attr_reader :classifications, :item_attributes

      # @param name [String] BT-153 Item name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        @classifications = []
        @item_attributes = []
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def tax_percent=(value)
        @tax_percent = Decimal.coerce(:tax_percent, value)
      end

      def classifications=(value)
        @classifications = Collection.check(:classifications, value)
      end

      def item_attributes=(value)
        @item_attributes = Collection.check(:item_attributes, value)
      end
    end
  end
end
