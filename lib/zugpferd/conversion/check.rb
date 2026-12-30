require "bigdecimal"
require_relative "../syntax/document"
require_relative "../syntax_binding"
require_relative "../cii/mapping"
require_relative "../rules/code_list"

module Zugpferd
  module Conversion
    # What a converted document breaks of the CEN Schematron of its target
    # syntax, as findings: amounts with more than two decimals (BR-DEC-01 to
    # BR-DEC-28) and codes outside their code list (BR-CL-01 to BR-CL-26).
    #
    # It is the policy of the converting path, apart from the serializers,
    # which write without checking. A converter does not refuse what it
    # finds: someone else's invoice is passed on as it is, and the caller
    # learns what its recipient's validator will reject (RFC 9413: neither
    # silently accept nor silently drop).
    #
    # It checks each value where the serializer of +syntax+ writes it, as
    # often as it writes it, e.g. the payment means code (BT-81) once per
    # credit transfer, and a code as the Schematron of that syntax reads it.
    module Check
      # Most decimals of an amount (BR-DEC-01 to BR-DEC-28)
      AMOUNT_DECIMALS = 2

      # @param document [Syntax::Document]
      # @param syntax [SyntaxBinding] the target syntax
      # @return [Array<InvalidValueError>] one per value, each with its
      #   business term; empty if the document keeps both kinds of rule
      def self.findings(document, syntax)
        checker = Checker.new(syntax)
        checker.document(document)
        checker.findings
      end

      # Walks a {Syntax::Document} and collects the findings
      class Checker
        attr_reader :findings

        def initialize(syntax)
          @syntax = syntax
          @findings = []
        end

        def document(doc)
          code(doc.type_code, Rules::CodeList::INVOICE_TYPE, "BT-3")
          doc.notes.each { |note| code(note.subject_code, Rules::CodeList::NOTE_SUBJECT, "BT-21") }
          code(doc.currency_code, Rules::CodeList::INVOICE_CURRENCY, "BT-5")
          code(doc.tax_currency_code, Rules::CodeList::TAX_CURRENCY, "BT-6")
          tax_point_date_code(doc) if ubl?
          identifier_scheme(doc.invoiced_object_identifier, Rules::CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-18-1")
          doc.additional_documents.each { |additional| code(additional.mime_code, Rules::CodeList::MIME, "BT-125-1") if additional.content }
          seller(doc.seller) if doc.seller
          buyer(doc.buyer) if doc.buyer
          payee(doc.payee) if doc.payee
          code(doc.seller_tax_representative&.postal_address&.country_code, Rules::CodeList::COUNTRY, "BT-69")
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

        def amount(value, business_term)
          return if value.nil?

          text = ValueFormatter.format_decimal(value)
          decimal = BigDecimal(text, exception: false)
          return if decimal && decimal == decimal.round(AMOUNT_DECIMALS)

          @findings << InvalidValueError.new(business_term, text, "amount of at most #{AMOUNT_DECIMALS} decimals")
        end

        def code(value, list, business_term)
          return if value.nil? || list.include?(value, @syntax)

          @findings << InvalidValueError.new(business_term, value.to_s, "code of #{list.id}")
        end

        def identifier_scheme(identifier, list, business_term)
          code(identifier&.scheme, list, business_term)
        end

        # The currency of an amount, where a reader found one, as UBL writes it
        def currency(currency_code, business_term)
          code(currency_code, Rules::CodeList::AMOUNT_CURRENCY, business_term) if ubl?
        end

        # BT-8: UBL writes it once, CII in each VAT breakdown entry, as the
        # code of UNTDID 2475
        def tax_point_date_code(doc)
          value = doc.tax_point_date_code
          return unless value

          value = CII::Mapping::TAX_POINT_DATE_CODES.key(value.to_s.strip) || value unless ubl?
          code(value, Rules::CodeList::TAX_POINT_DATE, "BT-8")
        end

        def address(address, business_term)
          code(address&.country_code, Rules::CodeList::COUNTRY, business_term)
        end

        def seller(seller)
          identifier_scheme(seller.electronic_address, Rules::CodeList::ELECTRONIC_ADDRESS_SCHEME, "BT-34-1")
          seller.identifiers.each { |identifier| identifier_scheme(identifier, Rules::CodeList::PARTY_IDENTIFIER_SCHEME, "BT-29-1") }
          address(seller.postal_address, "BT-40")
          identifier_scheme(seller.legal_registration_id, Rules::CodeList::LEGAL_REGISTRATION_SCHEME, "BT-30-1")
        end

        def buyer(buyer)
          identifier_scheme(buyer.electronic_address, Rules::CodeList::ELECTRONIC_ADDRESS_SCHEME, "BT-49-1")
          identifier_scheme(buyer.identifier, Rules::CodeList::PARTY_IDENTIFIER_SCHEME, "BT-46-1")
          address(buyer.postal_address, "BT-55")
          identifier_scheme(buyer.legal_registration_id, Rules::CodeList::LEGAL_REGISTRATION_SCHEME, "BT-47-1")
        end

        def payee(payee)
          identifier_scheme(payee.identifier, Rules::CodeList::PARTY_IDENTIFIER_SCHEME, "BT-60-1")
          identifier_scheme(payee.legal_registration_id, Rules::CodeList::LEGAL_REGISTRATION_SCHEME, "BT-61-1")
        end

        def delivery(delivery)
          identifier_scheme(delivery.location_identifier, Rules::CodeList::LOCATION_IDENTIFIER_SCHEME, "BT-71-1")
          address(delivery.deliver_to_address, "BT-80")
        end

        # Once per payment means element: one per credit transfer, at least one
        def payment_instructions(payment)
          [payment.credit_transfers.size, 1].max.times { code(payment.payment_means_code, Rules::CodeList::PAYMENT_MEANS, "BT-81") }
        end

        def allowance_charge(entry)
          charge = entry.charge_indicator
          currency(entry.currency_code, charge ? "BT-99" : "BT-92")
          code(entry.reason_code, charge ? Rules::CodeList::CHARGE_REASON : Rules::CodeList::ALLOWANCE_REASON, charge ? "BT-105" : "BT-98")
          amount(entry.amount, charge ? "BT-99" : "BT-92")
          amount(entry.base_amount, charge ? "BT-100" : "BT-93")
          code(entry.tax_category_code, Rules::CodeList::VAT_CATEGORY, charge ? "BT-102" : "BT-95")
        end

        def tax_breakdown(doc)
          breakdown = doc.tax_breakdown
          amount(breakdown.tax_amount, "BT-110")
          code(breakdown.currency_code, Rules::CodeList::AMOUNT_CURRENCY, "BT-110")
          breakdown.subtotals.each do |subtotal|
            amount(subtotal.taxable_amount, "BT-116")
            currency(subtotal.currency_code, "BT-116")
            amount(subtotal.tax_amount, "BT-117")
            code(subtotal.category_code, Rules::CodeList::VAT_CATEGORY, "BT-118")
            code(subtotal.exemption_reason_code, Rules::CodeList::VAT_EXEMPTION_REASON, "BT-121")
            tax_point_date_code(doc) unless ubl?
          end
          amount(breakdown.tax_amount_in_tax_currency, "BT-111") if doc.tax_currency_code
        end

        def monetary_totals(totals)
          amount(totals.line_extension_amount, "BT-106")
          amount(totals.allowance_total_amount, "BT-107")
          amount(totals.charge_total_amount, "BT-108")
          amount(totals.tax_exclusive_amount, "BT-109")
          amount(totals.tax_inclusive_amount, "BT-112")
          amount(totals.prepaid_amount, "BT-113")
          amount(totals.payable_rounding_amount, "BT-114")
          amount(totals.payable_amount, "BT-115")
        end

        def line_item(line)
          code(line.unit_code, Rules::CodeList::UNIT, "BT-130")
          amount(line.line_extension_amount, "BT-131")
          code(line.object_identifier_scheme, Rules::CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-128-1") if line.object_identifier
          line.allowance_charges.each do |entry|
            charge = entry.charge_indicator
            code(entry.reason_code, charge ? Rules::CodeList::CHARGE_REASON : Rules::CodeList::ALLOWANCE_REASON, charge ? "BT-145" : "BT-140")
            amount(entry.amount, charge ? "BT-141" : "BT-136")
            amount(entry.base_amount, charge ? "BT-142" : "BT-137")
          end
          item(line.item) if line.item
          code(line.price&.base_quantity_unit_code, Rules::CodeList::UNIT, "BT-150") if line.price&.base_quantity
        end

        def item(item)
          identifier_scheme(item.standard_identifier, Rules::CodeList::ITEM_IDENTIFIER_SCHEME, "BT-157-1")
          code(item.origin_country_code, Rules::CodeList::ORIGIN_COUNTRY, "BT-159")
          item.classifications.each { |classification| identifier_scheme(classification, Rules::CodeList::ITEM_CLASSIFICATION_SCHEME, "BT-158-1") }
          code(item.tax_category, Rules::CodeList::LINE_VAT_CATEGORY, "BT-151")
        end
      end
    end
  end
end
