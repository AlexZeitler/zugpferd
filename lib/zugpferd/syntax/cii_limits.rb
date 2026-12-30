require_relative "document"
require_relative "../payment_account_check"

module Zugpferd
  module Syntax
    module CII
      # What CII has no place for, as a fact of the syntax: the serializer
      # refuses it, and {Builder} refuses it for a CII target where the
      # document is built, before anything is written.
      class Limits
        include PaymentAccountCheck

        # The preceding invoices (BG-3) CII has a place for
        PRECEDING_INVOICES = 1

        # @param document [Syntax::Document]
        # @return [void]
        # @raise [UnwritableValueError] if there is more than one preceding invoice
        #   (BG-3), if the payment account name (BT-85) or the payment service provider
        #   identifier (BT-86) comes without the account (BT-84), if the payment card holder
        #   name (BT-88) comes without the card number (BT-87), if a VAT breakdown
        #   entry (BG-23) or a document level allowance or charge (BG-20/BG-21) is in
        #   another currency than the invoice (BT-5), if the VAT point date (BT-7) or
        #   its code (BT-8) comes without a VAT breakdown entry, or if an item price
        #   discount (BT-147) comes without the gross price (BT-148)
        def check(document)
          check_preceding_invoices(document)
          check_currencies(document)
          check_tax_point_date(document)
          check_price_discounts(document)
          check_payment_account(document.payment_instructions, SyntaxBinding::CII_D16B)
          check_payment_card(document.payment_instructions, SyntaxBinding::CII_D16B)
        end

        private

        # The schema allows a single ram:InvoiceReferencedDocument
        def check_preceding_invoices(doc)
          count = doc.preceding_invoices.size
          return if count <= PRECEDING_INVOICES

          raise UnwritableValueError.new("BG-3", syntax: SyntaxBinding::CII_D16B,
            limit: "CII has a place for one preceding invoice, and the document has #{count}",
            ways_out: ["keep one and name the others in the note (BT-22)", "write UBL"])
        end

        # CII states the currency of the VAT totals only. The amounts of the VAT
        # breakdown and of the allowances and charges are in the invoice
        # currency (BT-5), so one in another currency has no place
        def check_currencies(doc)
          entries = doc.allowance_charges.map { |entry| ["BG-20/BG-21", entry.currency_code] }
          entries += doc.tax_breakdown.subtotals.map { |entry| ["BG-23", entry.currency_code] } if doc.tax_breakdown
          business_term, currency = entries.find { |_term, code| code && code != doc.currency_code }
          return unless business_term

          raise UnwritableValueError.new(business_term, syntax: SyntaxBinding::CII_D16B,
            limit: "CII writes these amounts in the invoice currency (BT-5) #{doc.currency_code}, " \
                   "and the document has one in #{currency}",
            ways_out: ["convert the amount to #{doc.currency_code}", "write UBL"])
        end

        # CII writes the VAT point date (BT-7) and its code (BT-8) in a VAT
        # breakdown entry (ram:ApplicableTradeTax of the settlement)
        def check_tax_point_date(doc)
          return if doc.tax_breakdown&.subtotals&.any?

          business_terms = []
          business_terms << "BT-7" if doc.tax_point_date
          business_terms << "BT-8" if doc.tax_point_date_code
          return if business_terms.empty?

          business_term = business_terms.join(" and ")
          raise UnwritableValueError.new(business_term, syntax: SyntaxBinding::CII_D16B,
            limit: "CII writes it in a VAT breakdown entry (BG-23), and the document has none",
            ways_out: ["add the VAT breakdown, which EN 16931 requires (BR-CO-18)", "write UBL"])
        end

        # CII writes the item price discount (BT-147) as an allowance of the
        # gross price (BT-148), so it has no place without one
        def check_price_discounts(doc)
          line = doc.line_items.find { |item| item.price&.discount_amount && !item.price.gross_amount }
          return unless line

          raise UnwritableValueError.new("BT-147", syntax: SyntaxBinding::CII_D16B,
            limit: "CII writes the item price discount within the gross price (BT-148), " \
                   "and line #{line.id} has none",
            ways_out: ["add the gross price, the net price (BT-146) plus the discount", "write UBL"])
        end
      end
    end
  end
end
