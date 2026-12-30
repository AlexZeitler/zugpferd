require_relative "rule"

module Zugpferd
  module Rules
    # The rules that a value is there. Missing is nil and a blank text, as a
    # form field gives it: the Schematron tests normalize-space(...) != ''.
    module Mandatory
      def self.rule(id, business_term, requirement)
        Rule.new(ids: [id].compact, business_term: business_term, requirement: requirement) { |value| given?(value) }
      end
      private_class_method :rule

      def self.given?(value)
        case value
        when nil then false
        when String then !value.strip.empty?
        when Array then value.any?
        else true
        end
      end
      private_class_method :given?

      SPECIFICATION = rule("BR-01", "BT-24", "an invoice has a specification identifier")
      NUMBER = rule("BR-02", "BT-1", "an invoice has a number")
      ISSUE_DATE = rule("BR-03", "BT-2", "an invoice has an issue date")
      TYPE_CODE = rule("BR-04", "BT-3", "an invoice has a type code")
      CURRENCY = rule("BR-05", "BT-5", "an invoice has a currency code")
      SELLER_NAME = rule("BR-06", "BT-27", "the seller has a name")
      BUYER_NAME = rule("BR-07", "BT-44", "the buyer has a name")
      SELLER_ADDRESS = rule("BR-08", "BG-5", "the seller has a postal address")
      SELLER_COUNTRY = rule("BR-09", "BT-40", "the seller postal address contains the country code")
      BUYER_ADDRESS = rule("BR-10", "BG-8", "the buyer has a postal address")
      BUYER_COUNTRY = rule("BR-11", "BT-55", "the buyer postal address contains the country code")
      LINE_NET_TOTAL = rule("BR-12", "BT-106", "an invoice has the sum of its line net amounts")
      TOTAL_WITHOUT_VAT = rule("BR-13", "BT-109", "an invoice has its total without VAT")
      TOTAL_WITH_VAT = rule("BR-14", "BT-112", "an invoice has its total with VAT")
      AMOUNT_DUE = rule("BR-15", "BT-115", "an invoice has the amount due")
      LINES = rule("BR-16", "BG-25", "an invoice has at least one line")
      LINE_ID = rule("BR-21", "BT-126", "a line has an identifier")
      QUANTITY = rule("BR-22", "BT-129", "a line has a quantity")
      UNIT = rule("BR-23", "BT-130", "the quantity of a line has a unit code")
      LINE_NET = rule("BR-24", "BT-131", "a line has a net amount")
      ITEM_NAME = rule("BR-25", "BT-153", "the item of a line has a name")
      NET_PRICE = rule("BR-26", "BT-146", "the item of a line has a net price")
      ALLOWANCE = rule("BR-31", "BT-92", "a document level allowance has an amount")
      CHARGE = rule("BR-36", "BT-99", "a document level charge has an amount")
      TAXABLE = rule("BR-45", "BT-116", "a VAT breakdown entry has a taxable amount")
      CATEGORY_VAT = rule("BR-46", "BT-117", "a VAT breakdown entry has a VAT amount")
      CATEGORY_CODE = rule("BR-47", "BT-118", "a VAT breakdown entry has a VAT category code")
      DELIVER_TO_COUNTRY = rule("BR-57", "BT-80", "the deliver to address contains the country code")
      LINE_VAT_CATEGORY = rule("BR-CO-04", "BT-151", "a line has a VAT category code")
      # By their cardinality only, which has no rule number
      NOTE = rule(nil, "BT-22", "an invoice note (BG-1) has its text")

      # Every rule with a number, in the order of the rules
      ALL = [
        SPECIFICATION, NUMBER, ISSUE_DATE, TYPE_CODE, CURRENCY, SELLER_NAME, BUYER_NAME, SELLER_ADDRESS, SELLER_COUNTRY,
        BUYER_ADDRESS, BUYER_COUNTRY, LINE_NET_TOTAL, TOTAL_WITHOUT_VAT, TOTAL_WITH_VAT, AMOUNT_DUE, LINES, LINE_ID,
        QUANTITY, UNIT, LINE_NET, ITEM_NAME, NET_PRICE, ALLOWANCE, CHARGE, TAXABLE, CATEGORY_VAT, CATEGORY_CODE,
        DELIVER_TO_COUNTRY, LINE_VAT_CATEGORY
      ].freeze
    end
  end
end
