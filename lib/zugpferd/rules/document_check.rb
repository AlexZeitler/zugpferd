require_relative "finding"
require_relative "amounts"
require_relative "category_amount"
require_relative "code_list"
require_relative "mandatory"
require_relative "values"
require_relative "vat_category"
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
      # The rules it asks
      RULES = [
        *Mandatory::ALL, *Amounts::ALL, *Values::OF_A_DOCUMENT, CategoryAmount::RULE, *VatCategory.rules, *CodeList.rules
      ].freeze

      # @return [Array<Finding>]
      attr_reader :findings

      # @param syntax [SyntaxBinding]
      # @param rule_set [RuleSet] of the specification of the document
      def initialize(syntax, rule_set)
        @syntax = syntax
        @rule_set = rule_set
        @line = nil
        @findings = []
      end

      # @param doc [Document]
      # @return [void]
      def document(doc)
        header(doc)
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
        doc.line_items.each { |line| line_item(line, doc) }
      end

      private

      def header(doc)
        check(Mandatory::SPECIFICATION, doc.customization_id)
        check(Mandatory::NUMBER, doc.number)
        check(Mandatory::ISSUE_DATE, doc.issue_date)
        check(Mandatory::TYPE_CODE, doc.type_code)
        check(Mandatory::CURRENCY, doc.currency_code)
        party(doc.seller, Mandatory::SELLER_NAME, Mandatory::SELLER_ADDRESS, Mandatory::SELLER_COUNTRY)
        party(doc.buyer, Mandatory::BUYER_NAME, Mandatory::BUYER_ADDRESS, Mandatory::BUYER_COUNTRY)
        check(Mandatory::LINES, doc.line_items, shown: nil)
      end

      # UBL asks for the country code of an address, CII also without one
      def party(party, name, address, country)
        check(name, party&.name)
        check(address, party&.postal_address, shown: nil)
        check(country, party&.postal_address&.country_code) if party&.postal_address || !ubl?
      end

      def ubl?
        @syntax.ubl?
      end

      def check(rule, value, shown: value)
        finding = rule.finding(value, @syntax, shown: shown) or return

        @findings << finding.with(line: @line, level: @rule_set.level(rule))
      end

      def amount(value, rule)
        check(rule, value)
      end

      def code(value, list, business_term)
        @rule_set.code_lists(list).each { |asked| check(asked.at(business_term), value) }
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
        check(Values::SELLER_IDENTIFICATION, seller, shown: nil)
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
        check(Mandatory::DELIVER_TO_COUNTRY, delivery.deliver_to_address.country_code) if delivery.deliver_to_address
        period = delivery.invoicing_period
        check(Values::INVOICING_PERIOD_ORDER, period, shown: period.end_date) if period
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

        check(charge ? Mandatory::CHARGE : Mandatory::ALLOWANCE, entry.amount)
        rate(entry.tax_category_code, entry.tax_percent, charge ? VatCategory::CHARGE : VatCategory::ALLOWANCE)
        currency(entry.currency_code, charge ? "BT-99" : "BT-92")
        code(entry.reason_code, charge ? CodeList::CHARGE_REASON : CodeList::ALLOWANCE_REASON, charge ? "BT-105" : "BT-98")
        amount(entry.amount, charge ? Amounts::CHARGE : Amounts::ALLOWANCE)
        amount(entry.base_amount, charge ? Amounts::CHARGE_BASE : Amounts::ALLOWANCE_BASE)
        code(entry.tax_category_code, CodeList::VAT_CATEGORY, charge ? "BT-102" : "BT-95")
      end

      def tax_breakdown(doc)
        breakdown = doc.tax_breakdown
        amount(breakdown.tax_amount, Amounts::VAT_TOTAL)
        code(breakdown.currency_code, CodeList::AMOUNT_CURRENCY, "BT-110")
        breakdown.subtotals.each do |subtotal|
          check(Mandatory::TAXABLE, subtotal.taxable_amount)
          check(Mandatory::CATEGORY_VAT, subtotal.tax_amount)
          check(Mandatory::CATEGORY_CODE, subtotal.category_code)
          check(CategoryAmount::RULE, CategoryAmount.new(tax_amount: subtotal.tax_amount, taxable_amount: subtotal.taxable_amount, rate: subtotal.percent), shown: subtotal.tax_amount)
          category = VatCategory.for(subtotal.category_code)
          check(category.exemption_rule, subtotal, shown: nil) if category
          amount(subtotal.taxable_amount, Amounts::TAXABLE)
          currency(subtotal.currency_code, "BT-116")
          amount(subtotal.tax_amount, Amounts::CATEGORY_VAT)
          # In CII the breakdown and the line share ram:ApplicableTradeTax,
          # and with it BR-CL-18
          code(subtotal.category_code, ubl? ? CodeList::VAT_CATEGORY : CodeList::LINE_VAT_CATEGORY, "BT-118")
          code(subtotal.exemption_reason_code, CodeList::VAT_EXEMPTION_REASON, "BT-121")
          tax_point_date_code(doc) unless ubl?
        end
        amount(breakdown.tax_amount_in_tax_currency, Amounts::VAT_TOTAL_IN_ACCOUNTING_CURRENCY) if doc.tax_currency_code
      end

      def monetary_totals(totals)
        check(Mandatory::LINE_NET_TOTAL, totals.line_extension_amount)
        check(Mandatory::TOTAL_WITHOUT_VAT, totals.tax_exclusive_amount)
        check(Mandatory::TOTAL_WITH_VAT, totals.tax_inclusive_amount)
        check(Mandatory::AMOUNT_DUE, totals.payable_amount)
        amount(totals.line_extension_amount, Amounts::LINE_NET_TOTAL)
        amount(totals.allowance_total_amount, Amounts::ALLOWANCE_TOTAL)
        amount(totals.charge_total_amount, Amounts::CHARGE_TOTAL)
        amount(totals.tax_exclusive_amount, Amounts::TOTAL_WITHOUT_VAT)
        amount(totals.tax_inclusive_amount, Amounts::TOTAL_WITH_VAT)
        amount(totals.prepaid_amount, Amounts::PREPAID)
        amount(totals.payable_rounding_amount, Amounts::ROUNDING)
        amount(totals.payable_amount, Amounts::DUE)
      end

      # The rate of a VAT category, where the category has rules of its own
      def rate(code, percent, place)
        category = VatCategory.for(code)
        check(category.rate_rule(place), percent) if category
      end

      def mandatory_in_line(line)
        check(Mandatory::LINE_ID, line.id)
        check(Mandatory::QUANTITY, line.invoiced_quantity)
        # The unit is an attribute of the quantity
        check(Mandatory::UNIT, (line.unit_code if line.invoiced_quantity), shown: nil)
        check(Mandatory::LINE_NET, line.line_extension_amount)
        check(Mandatory::ITEM_NAME, line.item&.name)
        check(Mandatory::NET_PRICE, line.price&.amount)
        check(Mandatory::LINE_VAT_CATEGORY, line.item&.tax_category)
      end

      def line_item(line, doc)
        @line = line.id
        mandatory_in_line(line)
        check(Values::NET_PRICE, line.price&.amount)
        period = Document::Period.new(start_date: line.period_start_date, end_date: line.period_end_date)
        check(Values::LINE_PERIOD_ORDER, period, shown: period.end_date)
        check(Values::LINE_PERIOD_START, Values::LinePeriods.new(line: period, invoicing: doc.delivery&.invoicing_period), shown: period.start_date)
        check(Values::LINE_NET_AMOUNT, line_amounts(line, doc.currency_code), shown: line.line_extension_amount)
        rate(line.item&.tax_category, line.item&.tax_percent, VatCategory::LINE)
        code(line.unit_code, CodeList::UNIT, "BT-130")
        amount(line.line_extension_amount, Amounts::LINE_NET)
        code(line.object_identifier_scheme, CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-128-1") if line.object_identifier
        line.allowance_charges.each do |entry|
          charge = entry.charge_indicator
          next if charge.nil?

          code(entry.reason_code, charge ? CodeList::CHARGE_REASON : CodeList::ALLOWANCE_REASON, charge ? "BT-145" : "BT-140")
          amount(entry.amount, charge ? Amounts::LINE_CHARGE : Amounts::LINE_ALLOWANCE)
          amount(entry.base_amount, charge ? Amounts::LINE_CHARGE_BASE : Amounts::LINE_ALLOWANCE_BASE)
        end
        item(line.item) if line.item
        code(line.price&.base_quantity_unit_code, CodeList::UNIT, "BT-150") if line.price&.base_quantity
        @line = nil
      end

      # As PEPPOL-EN16931-R120 calculates it: a missing quantity counts as 1, a
      # missing amount or price as 0, a base quantity of 0 as 1
      def line_amounts(line, currency_code)
        base_quantity = line.price&.base_quantity
        base_quantity = 1 if base_quantity.nil? || base_quantity.zero?
        allowances, charges = [false, true].map do |charge|
          amounts = line.allowance_charges.select { |entry| entry.charge_indicator == charge }.filter_map(&:amount)
          CategoryAmount.round(amounts.sum(BigDecimal(0)), 2)
        end
        net = (line.invoiced_quantity || BigDecimal(1)) * (line.price&.amount || 0) / base_quantity
        Values::LineAmounts.new(net_amount: line.line_extension_amount || BigDecimal(0), expected: net + charges - allowances,
          slack: BigDecimal((currency_code == "HUF") ? "0.5" : "0.02"))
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
