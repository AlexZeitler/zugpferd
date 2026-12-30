require_relative "finding"
require_relative "amount_rule"
require_relative "code_list"
require_relative "../document"
require_relative "../cii/mapping"

module Zugpferd
  module Rules
    # Walks a {Document} and asks the rule of each value, see {Rules.check}.
    #
    # It asks once for each place the serializer of the syntax writes a value
    # at, e.g. for the payment means code (BT-81) once per credit transfer,
    # as the Schematron reports it.
    class DocumentCheck
      # @return [Array<Finding>]
      attr_reader :findings

      # @param syntax [SyntaxBinding]
      def initialize(syntax)
        @syntax = syntax
        @findings = []
      end

      # @param doc [Document]
      # @return [void]
      def document(doc)
        code(doc.type_code, CodeList::INVOICE_TYPE, "BT-3")
        doc.notes.each { |note| code(note.subject_code, CodeList::NOTE_SUBJECT, "BT-21") }
        code(doc.currency_code, CodeList::INVOICE_CURRENCY, "BT-5")
        code(doc.tax_currency_code, CodeList::TAX_CURRENCY, "BT-6")
        tax_point_date_code(doc) if ubl?
        identifier_scheme(doc.invoiced_object_identifier, CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-18-1")
        doc.additional_documents.each { |additional| code(additional.mime_code, CodeList::MIME, "BT-125-1") if additional.content }
        seller(doc.seller) if doc.seller
        buyer(doc.buyer) if doc.buyer
        payee(doc.payee) if doc.payee
        code(doc.seller_tax_representative&.postal_address&.country_code, CodeList::COUNTRY, "BT-69")
        delivery(doc.delivery) if doc.delivery
        payment_instructions(doc.payment_instructions) if doc.payment_instructions
        doc.allowance_charges.each { |allowance_charge| allowance_charge(allowance_charge) }
        tax_breakdown(doc) if doc.tax_breakdown
        monetary_totals(doc.monetary_totals) if doc.monetary_totals
        doc.line_items.each { |line| line_item(line) }
      end

      private

      def ubl?
        @syntax.ubl?
      end

      def amount(value, rule)
        add rule.finding(value)
      end

      def code(value, list, business_term)
        add list.finding(value, @syntax, business_term)
      end

      def add(finding)
        @findings << finding if finding
      end

      def identifier_scheme(identifier, list, business_term)
        code(identifier&.scheme, list, business_term)
      end

      # The currency of an amount, where a reader found one, as UBL writes it
      def currency(currency_code, business_term)
        code(currency_code, CodeList::AMOUNT_CURRENCY, business_term) if ubl?
      end

      # BT-8: UBL writes it once, CII in each VAT breakdown entry, as the
      # code of UNTDID 2475
      def tax_point_date_code(doc)
        value = doc.tax_point_date_code
        return unless value

        value = CII::Mapping::TAX_POINT_DATE_CODES.key(value.to_s.strip) || value unless ubl?
        code(value, CodeList::TAX_POINT_DATE, "BT-8")
      end

      def address(address, business_term)
        code(address&.country_code, CodeList::COUNTRY, business_term)
      end

      def seller(seller)
        identifier_scheme(seller.electronic_address, CodeList::ELECTRONIC_ADDRESS_SCHEME, "BT-34-1")
        seller.identifiers.each { |identifier| identifier_scheme(identifier, CodeList::PARTY_IDENTIFIER_SCHEME, "BT-29-1") }
        address(seller.postal_address, "BT-40")
        identifier_scheme(seller.legal_registration_id, CodeList::LEGAL_REGISTRATION_SCHEME, "BT-30-1")
      end

      def buyer(buyer)
        identifier_scheme(buyer.electronic_address, CodeList::ELECTRONIC_ADDRESS_SCHEME, "BT-49-1")
        identifier_scheme(buyer.identifier, CodeList::PARTY_IDENTIFIER_SCHEME, "BT-46-1")
        address(buyer.postal_address, "BT-55")
        identifier_scheme(buyer.legal_registration_id, CodeList::LEGAL_REGISTRATION_SCHEME, "BT-47-1")
      end

      def payee(payee)
        identifier_scheme(payee.identifier, CodeList::PARTY_IDENTIFIER_SCHEME, "BT-60-1")
        identifier_scheme(payee.legal_registration_id, CodeList::LEGAL_REGISTRATION_SCHEME, "BT-61-1")
      end

      def delivery(delivery)
        identifier_scheme(delivery.location_identifier, CodeList::LOCATION_IDENTIFIER_SCHEME, "BT-71-1")
        address(delivery.deliver_to_address, "BT-80")
      end

      # Once per payment means element: one per credit transfer, at least one
      def payment_instructions(payment)
        [payment.credit_transfers.size, 1].max.times { code(payment.payment_means_code, CodeList::PAYMENT_MEANS, "BT-81") }
      end

      # The rules are for an allowance or a charge, so none is for an entry
      # without the indicator that tells which it is
      def allowance_charge(entry)
        charge = entry.charge_indicator
        return if charge.nil?

        currency(entry.currency_code, charge ? "BT-99" : "BT-92")
        code(entry.reason_code, charge ? CodeList::CHARGE_REASON : CodeList::ALLOWANCE_REASON, charge ? "BT-105" : "BT-98")
        amount(entry.amount, charge ? AmountRule::CHARGE : AmountRule::ALLOWANCE)
        amount(entry.base_amount, charge ? AmountRule::CHARGE_BASE : AmountRule::ALLOWANCE_BASE)
        code(entry.tax_category_code, CodeList::VAT_CATEGORY, charge ? "BT-102" : "BT-95")
      end

      def tax_breakdown(doc)
        breakdown = doc.tax_breakdown
        amount(breakdown.tax_amount, AmountRule::VAT_TOTAL)
        code(breakdown.currency_code, CodeList::AMOUNT_CURRENCY, "BT-110")
        breakdown.subtotals.each do |subtotal|
          amount(subtotal.taxable_amount, AmountRule::TAXABLE)
          currency(subtotal.currency_code, "BT-116")
          amount(subtotal.tax_amount, AmountRule::CATEGORY_VAT)
          # In CII the breakdown and the line share ram:ApplicableTradeTax,
          # and with it BR-CL-18
          code(subtotal.category_code, ubl? ? CodeList::VAT_CATEGORY : CodeList::LINE_VAT_CATEGORY, "BT-118")
          code(subtotal.exemption_reason_code, CodeList::VAT_EXEMPTION_REASON, "BT-121")
          tax_point_date_code(doc) unless ubl?
        end
        amount(breakdown.tax_amount_in_tax_currency, AmountRule::VAT_TOTAL_IN_ACCOUNTING_CURRENCY) if doc.tax_currency_code
      end

      def monetary_totals(totals)
        amount(totals.line_extension_amount, AmountRule::LINE_NET_TOTAL)
        amount(totals.allowance_total_amount, AmountRule::ALLOWANCE_TOTAL)
        amount(totals.charge_total_amount, AmountRule::CHARGE_TOTAL)
        amount(totals.tax_exclusive_amount, AmountRule::TOTAL_WITHOUT_VAT)
        amount(totals.tax_inclusive_amount, AmountRule::TOTAL_WITH_VAT)
        amount(totals.prepaid_amount, AmountRule::PREPAID)
        amount(totals.payable_rounding_amount, AmountRule::ROUNDING)
        amount(totals.payable_amount, AmountRule::DUE)
      end

      def line_item(line)
        code(line.unit_code, CodeList::UNIT, "BT-130")
        amount(line.line_extension_amount, AmountRule::LINE_NET)
        code(line.object_identifier_scheme, CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-128-1") if line.object_identifier
        line.allowance_charges.each do |entry|
          charge = entry.charge_indicator
          next if charge.nil?

          code(entry.reason_code, charge ? CodeList::CHARGE_REASON : CodeList::ALLOWANCE_REASON, charge ? "BT-145" : "BT-140")
          amount(entry.amount, charge ? AmountRule::LINE_CHARGE : AmountRule::LINE_ALLOWANCE)
          amount(entry.base_amount, charge ? AmountRule::LINE_CHARGE_BASE : AmountRule::LINE_ALLOWANCE_BASE)
        end
        item(line.item) if line.item
        code(line.price&.base_quantity_unit_code, CodeList::UNIT, "BT-150") if line.price&.base_quantity
      end

      def item(item)
        identifier_scheme(item.standard_identifier, CodeList::ITEM_IDENTIFIER_SCHEME, "BT-157-1")
        code(item.origin_country_code, CodeList::ORIGIN_COUNTRY, "BT-159")
        item.classifications.each { |classification| identifier_scheme(classification, CodeList::ITEM_CLASSIFICATION_SCHEME, "BT-158-1") }
        code(item.tax_category, CodeList::LINE_VAT_CATEGORY, "BT-151")
      end
    end
  end
end
