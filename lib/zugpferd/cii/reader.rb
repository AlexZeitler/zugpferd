require "nokogiri"
require "date"
require "bigdecimal"
require_relative "mapping"
require_relative "../value_parser"
require_relative "../xml_input"

module Zugpferd
  module CII
    # Reads UN/CEFACT CII CrossIndustryInvoice XML into the appropriate model class.
    #
    # @example
    #   doc = Zugpferd::CII::Reader.new.read(File.read("invoice.xml"))
    #
    # @example A document parsed with the caller's own options
    #   document = Nokogiri::XML(File.read("invoice.xml"), nil, nil, parse_options)
    #   doc = Zugpferd::CII::Reader.new.read(document)
    class Reader
      include Mapping
      include ValueParser

      # Raised when BT-110 is missing and the VAT breakdown (BG-23) does not sum to 0.
      class MissingTaxTotalError < Zugpferd::MissingValueError
        # @param message [String] what the VAT breakdown shows instead
        def initialize(message)
          super("BT-110", message)
        end
      end

      # Model class per type code (BT-3), see {Model::DocumentTypes}
      TYPE_CODE_MAP = Model::DocumentTypes::CLASSES

      # Reads a CII CrossIndustryInvoice.
      #
      # A +Nokogiri::XML::Document+ is read as it is, so the caller decides on
      # the parse options, e.g. +HUGE+ for an embedded attachment above 10 MB.
      # The document is neither parsed again nor modified. Any other input,
      # such as a String, an open file or the +Pathname+ of a file, is handed
      # to Nokogiri and parsed strictly with the default limits of libxml2.
      #
      # @param xml [String, IO, Pathname, Nokogiri::XML::Document] valid CII D16B XML, or a document parsed from it
      # @return [Model::BillingDocument]
      # @raise [Nokogiri::XML::SyntaxError] if +xml+ is not a document and is not well-formed XML
      # @raise [DoctypeError] if +xml+ has a document type declaration
      # @raise [ArgumentError] if +xml+ is a document without a root element, or an HTML document
      # @raise [MissingTaxTotalError] if BT-110 is missing and the VAT breakdown does not sum to 0
      # @raise [Zugpferd::InvalidValueError] if a decimal is not an xsd:decimal or has more than
      #   {Zugpferd::ValueParser::MAX_DIGITS} digits, a date is not in format 102, a charge indicator
      #   is not an xsd:boolean, or an attached document is not valid xsd:base64Binary
      # @raise [Zugpferd::MissingValueError] if a mandatory amount, quantity or charge indicator is missing
      def read(xml)
        build_invoice(XmlInput.root(xml))
      end

      private

      def build_invoice(root)
        agreement = root.at_xpath(AGREEMENT, NS)
        settlement = root.at_xpath(SETTLEMENT, NS)
        delivery = root.at_xpath(DELIVERY, NS)
        period = settlement&.at_xpath(BILLING_PERIOD, NS)
        type_code = text(root, INVOICE[:type_code])
        model_class = Model::DocumentTypes.class_for(type_code)

        model_class.new(
          number: text(root, INVOICE[:number]),
          issue_date: required_date(root, INVOICE[:issue_date], "BT-2"),
          due_date: date(settlement, PAYMENT_TERMS_DUE_DATE, "BT-9"),
          delivery: build_delivery(delivery, period),
          type_code: type_code,
          currency_code: text(root, INVOICE_SETTLEMENT[:currency_code]),
          tax_currency_code: text(root, INVOICE_SETTLEMENT[:tax_currency_code]),
          tax_point_date: date(settlement, TAX_POINT_DATE, "BT-7"),
          tax_point_date_code: (tax_point_date_code(settlement) if settlement),
          buyer_reference: text(root, INVOICE_SETTLEMENT[:buyer_reference]),
          purchase_order_reference: text(root, INVOICE_SETTLEMENT[:purchase_order_reference]),
          seller_order_reference: text(root, INVOICE_SETTLEMENT[:seller_order_reference]),
          receiving_advice_reference: (text(delivery, RECEIVING_ADVICE_REFERENCE) if delivery),
          despatch_advice_reference: (text(delivery, DESPATCH_ADVICE_REFERENCE) if delivery),
          tender_or_lot_reference: (text(agreement, TENDER_OR_LOT_REFERENCE) if agreement),
          invoiced_object_identifier: build_object_identifier(agreement&.at_xpath(INVOICED_OBJECT_IDENTIFIER, NS)),
          contract_reference: text(root, INVOICE_SETTLEMENT[:contract_reference]),
          project_reference: text(root, INVOICE_SETTLEMENT[:project_reference]),
          buyer_accounting_reference: text(root, INVOICE_SETTLEMENT[:buyer_accounting_reference]),
          customization_id: text(root, INVOICE[:customization_id]),
          profile_id: text(root, INVOICE[:profile_id]),
          notes: root.xpath(NOTE, NS).map { |node| build_note(node) },
          payment_terms: (text(settlement, PAYMENT_TERMS_NOTE) if settlement),
          seller: build_seller(root.at_xpath(SELLER, NS)),
          buyer: build_buyer(root.at_xpath(BUYER, NS)),
          payee: build_payee(settlement&.at_xpath(PAYEE, NS)),
          seller_tax_representative: build_tax_representative(root.at_xpath(SELLER_TAX_REPRESENTATIVE, NS)),
          line_items: root.xpath(INVOICE_LINE, NS).map { |n| build_line_item(n) },
          allowance_charges: settlement ? build_allowance_charges(settlement) : [],
          preceding_invoices: settlement ? build_preceding_invoices(settlement) : [],
          additional_documents: agreement ? build_additional_documents(agreement) : [],
          tax_breakdown: build_tax_breakdown(settlement),
          monetary_totals: build_monetary_totals(settlement&.at_xpath(MONETARY_TOTAL, NS)),
          payment_instructions: build_payment_instructions(settlement)
        )
      end

      def build_seller(node)
        return nil unless node

        Model::Seller.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifiers: node.xpath(PARTY[:identifiers], NS).map { |element| build_identifier(element) },
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], NS)),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          tax_registration_identifier: text(node, PARTY[:tax_registration_identifier]),
          legal_form: text(node, PARTY[:legal_form]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], NS)),
          postal_address: build_party_address(node, Model::SellerAddress),
          contact: build_party_contact(node, Model::SellerContact)
        )
      end

      def build_buyer(node)
        return nil unless node

        Model::Buyer.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifier: build_identifier(node.at_xpath(PARTY[:identifiers], NS)),
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], NS)),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], NS)),
          postal_address: build_party_address(node, Model::BuyerAddress),
          contact: build_party_contact(node, Model::BuyerContact)
        )
      end

      # BT-59 to BT-61
      def build_payee(node)
        return nil unless node

        Model::Payee.new(
          name: text(node, PARTY[:name]),
          identifier: build_identifier(node.at_xpath(PARTY[:identifiers], NS)),
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], NS))
        )
      end

      # BT-62, BT-63 and BG-12
      def build_tax_representative(node)
        return nil unless node

        Model::SellerTaxRepresentative.new(
          name: text(node, PARTY[:name]),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          postal_address: build_party_address(node, Model::SellerTaxRepresentativeAddress)
        )
      end

      def build_identifier(element)
        Model::Identifier.new(value: element.text, scheme: element["schemeID"]) if element
      end

      # The invoiced object identifier (BT-18) or the line object identifier
      # (BT-128), an additional referenced document with type code 130
      def build_object_identifier(node)
        return nil unless node

        Model::Identifier.new(
          value: text(node, LINE_OBJECT_IDENTIFIER_FIELDS[:id]),
          scheme: text(node, LINE_OBJECT_IDENTIFIER_FIELDS[:scheme])
        )
      end

      def build_note(node)
        Model::InvoiceNote.new(
          content: text(node, NOTE_FIELDS[:content]),
          subject_code: text(node, NOTE_FIELDS[:subject_code])
        )
      end

      # BT-8 as the code of UNTDID 2005 that EN 16931 has, see
      # TAX_POINT_DATE_CODES. A code in neither list stays as it is, so that
      # nothing is lost; strict mode refuses it when writing (BR-CL-06)
      def tax_point_date_code(settlement_node)
        code = text(settlement_node, TAX_POINT_DATE_CODE)
        TAX_POINT_DATE_CODES.fetch(code&.strip, code)
      end

      def build_party_address(party_node, address_class)
        addr_node = party_node.at_xpath(POSTAL_ADDRESS, NS)
        build_address(addr_node, address_class) if addr_node
      end

      def build_party_contact(party_node, contact_class)
        contact_node = party_node.at_xpath(CONTACT, NS)
        build_contact(contact_node, contact_class) if contact_node
      end

      def build_address(node, address_class)
        address_class.new(
          country_code: text(node, ADDRESS[:country_code]),
          street_name: text(node, ADDRESS[:street_name]),
          additional_street_name: text(node, ADDRESS[:additional_street_name]),
          address_line_3: text(node, ADDRESS[:address_line_3]),
          city_name: text(node, ADDRESS[:city_name]),
          postal_zone: text(node, ADDRESS[:postal_zone]),
          country_subdivision: text(node, ADDRESS[:country_subdivision])
        )
      end

      # BG-13, with the invoicing period (BG-14) from the settlement; nil
      # without any of its terms
      def build_delivery(delivery_node, period_node)
        terms = {invoicing_period: build_invoicing_period(period_node)}
        if delivery_node
          terms.merge!(
            party_name: text(delivery_node, DELIVER_TO_PARTY_NAME),
            location_identifier: build_identifier(delivery_node.at_xpath(DELIVER_TO_LOCATION, NS)),
            actual_delivery_date: date(delivery_node, DELIVERY_DATE, "BT-72"),
            deliver_to_address: build_deliver_to_address(delivery_node)
          )
        end
        Model::Delivery.new(**terms) unless terms.values.all?(&:nil?)
      end

      def build_invoicing_period(node)
        start_date = date(node, BILLING_PERIOD_FIELDS[:start_date], "BT-73")
        end_date = date(node, BILLING_PERIOD_FIELDS[:end_date], "BT-74")
        Model::InvoicingPeriod.new(start_date: start_date, end_date: end_date) if start_date || end_date
      end

      def build_deliver_to_address(delivery_node)
        addr_node = delivery_node.at_xpath(DELIVER_TO_ADDRESS, NS)
        build_address(addr_node, Model::DeliverToAddress) if addr_node
      end

      def build_contact(node, contact_class)
        contact_class.new(
          name: text(node, CONTACT_FIELDS[:name]),
          telephone: text(node, CONTACT_FIELDS[:telephone]),
          email: text(node, CONTACT_FIELDS[:email])
        )
      end

      def build_payment_instructions(settlement_node)
        return nil unless settlement_node

        means_nodes = settlement_node.xpath(PAYMENT_MEANS, NS)
        return nil if means_nodes.empty?

        payment = ->(field) { text(settlement_node, "#{PAYMENT_MEANS}/#{PAYMENT.fetch(field)}") }

        Model::PaymentInstructions.new(
          payment_means_code: payment.call(:payment_means_code),
          payment_means_text: payment.call(:payment_means_text),
          payment_id: text(settlement_node, PAYMENT_REFERENCE),
          credit_transfers: means_nodes.filter_map { |node| build_credit_transfer(node) },
          payment_card: build_payment_card(settlement_node.at_xpath("#{PAYMENT_MEANS}/#{PAYMENT_CARD}", NS)),
          direct_debit: build_direct_debit(settlement_node)
        )
      end

      # BG-18, nil without any of its values
      def build_payment_card(node)
        return nil unless node

        terms = PAYMENT_CARD_FIELDS.transform_values { |xpath| text(node, xpath) }
        Model::PaymentCard.new(**terms) unless terms.values.all?(&:nil?)
      end

      # BG-19, nil without any of its values
      def build_direct_debit(settlement_node)
        terms = {
          mandate_reference: text(settlement_node, PAYMENT_TERMS_MANDATE),
          creditor_reference_id: text(settlement_node, CREDITOR_REFERENCE_ID),
          debited_account_id: text(settlement_node, "#{PAYMENT_MEANS}/#{DEBITED_ACCOUNT}")
        }
        Model::DirectDebit.new(**terms) unless terms.values.all?(&:nil?)
      end

      # BG-17 of one payment means, nil if it has neither an account nor a
      # payment service provider
      def build_credit_transfer(means_node)
        return nil unless means_node.at_xpath(CREDIT_TRANSFER, NS)

        Model::CreditTransfer.new(
          account_id: text(means_node, CREDIT_TRANSFER_FIELDS[:account_id]),
          account_name: text(means_node, CREDIT_TRANSFER_FIELDS[:account_name]),
          payment_service_provider_id: text(means_node, CREDIT_TRANSFER_FIELDS[:payment_service_provider_id])
        )
      end

      def build_tax_breakdown(settlement_node)
        return nil unless settlement_node

        totals_node = settlement_node.at_xpath(MONETARY_TOTAL, NS)
        tax_totals = totals_node ? totals_node.xpath(TOTALS[:tax_total_amount], NS).to_a : []
        invoice_currency = text(settlement_node, TAX_FALLBACK_CURRENCY)
        tax_currency = text(settlement_node, TAX_CURRENCY)
        tax_total_node = invoice_tax_total(tax_totals, invoice_currency, tax_currency)
        currency = tax_total_node ? tax_total_node["currencyID"] : invoice_currency

        subtotals = settlement_node.xpath(TAX_SUBTOTAL, NS).map do |sub|
          Model::TaxSubtotal.new(
            taxable_amount: required_decimal(sub, TAX[:taxable_amount], "BT-116"),
            tax_amount: required_decimal(sub, TAX[:tax_amount], "BT-117"),
            category_code: text(sub, TAX[:category_code]),
            percent: decimal(sub, TAX[:percent], "BT-119"),
            currency_code: currency,
            exemption_reason: text(sub, TAX[:exemption_reason]),
            exemption_reason_code: text(sub, TAX[:exemption_reason_code])
          )
        end

        breakdown = Model::TaxBreakdown.new(
          tax_amount: tax_total_node ? tax_total(tax_total_node, "BT-110") : zero_tax_total(subtotals),
          currency_code: currency
        )
        breakdown.subtotals = subtotals

        if tax_currency
          other = tax_totals.find { |n| !n.equal?(tax_total_node) && n["currencyID"] == tax_currency }
          breakdown.tax_amount_in_tax_currency = tax_total(other, "BT-111") if other
        end

        breakdown
      end

      def tax_total(node, business_term)
        parse_decimal(simple_text(node, business_term), business_term)
      end

      # The ram:TaxTotalAmount with BT-110. With a VAT accounting currency
      # (BT-6) there is a second one with BT-111, in either order. BT-110 is
      # the one in the invoice currency (BT-5); without such, the first that
      # is not in BT-6. +nil+ if there is none, which BR-CO-15 allows.
      def invoice_tax_total(tax_totals, invoice_currency, tax_currency)
        tax_totals.find { |n| n["currencyID"] == invoice_currency } ||
          tax_totals.find { |n| tax_currency.nil? || n["currencyID"] != tax_currency }
      end

      # BR-CO-15 lets CII omit BT-110 on invoices without VAT. A breakdown
      # that shows VAT contradicts that, even where the Schematron passes it.
      def zero_tax_total(subtotals)
        sum = subtotals.sum(BigDecimal(0), &:tax_amount)
        return sum if subtotals.any? && sum.zero?

        raise MissingTaxTotalError,
          "Invoice total VAT amount (BT-110) is missing and the VAT breakdown (BG-23) " \
          "#{subtotals.empty? ? "is empty" : "sums to #{sum.to_s("F")}"}"
      end

      def build_monetary_totals(node)
        return nil unless node

        Model::MonetaryTotals.new(
          line_extension_amount: required_decimal(node, TOTALS[:line_extension_amount], "BT-106"),
          tax_exclusive_amount: required_decimal(node, TOTALS[:tax_exclusive_amount], "BT-109"),
          tax_inclusive_amount: required_decimal(node, TOTALS[:tax_inclusive_amount], "BT-112"),
          prepaid_amount: decimal(node, TOTALS[:prepaid_amount], "BT-113"),
          payable_rounding_amount: decimal(node, TOTALS[:payable_rounding_amount], "BT-114"),
          allowance_total_amount: decimal(node, TOTALS[:allowance_total_amount], "BT-107"),
          charge_total_amount: decimal(node, TOTALS[:charge_total_amount], "BT-108"),
          payable_amount: required_decimal(node, TOTALS[:payable_amount], "BT-115")
        )
      end

      def build_line_item(node)
        item_node = node.at_xpath(ITEM, NS)
        price_node = node.at_xpath(PRICE, NS)
        gross_price_node = node.at_xpath(GROSS_PRICE, NS)
        tax_node = node.at_xpath(ITEM_TAX, NS)
        period_node = node.at_xpath(LINE_PERIOD, NS)
        object_identifier = build_object_identifier(node.at_xpath(LINE_OBJECT_IDENTIFIER, NS))

        Model::LineItem.new(
          id: text(node, LINE[:id]),
          invoiced_quantity: required_decimal(node, LINE[:invoiced_quantity], "BT-129"),
          unit_code: node.at_xpath(LINE[:unit_code], NS)&.text,
          line_extension_amount: required_decimal(node, LINE[:line_extension_amount], "BT-131"),
          note: text(node, LINE[:note]),
          object_identifier: object_identifier&.value,
          object_identifier_scheme: object_identifier&.scheme,
          purchase_order_line_reference: text(node, LINE[:purchase_order_line_reference]),
          buyer_accounting_reference: text(node, LINE[:buyer_accounting_reference]),
          period_start_date: date(period_node, LINE_PERIOD_FIELDS[:start_date], "BT-134"),
          period_end_date: date(period_node, LINE_PERIOD_FIELDS[:end_date], "BT-135"),
          allowance_charges: node.xpath(LINE_ALLOWANCE_CHARGE, NS).map { |n| build_line_allowance_charge(n) },
          item: build_item(item_node, tax_node),
          price: build_price(price_node, gross_price_node)
        )
      end

      def build_line_allowance_charge(node)
        charge = charge?(node, Model::LineAllowanceCharge::INDICATOR_TERM)
        terms = charge ? Model::LineAllowanceCharge::CHARGE_TERMS : Model::LineAllowanceCharge::ALLOWANCE_TERMS
        Model::LineAllowanceCharge.new(
          charge_indicator: charge,
          reason: text(node, ALLOWANCE_CHARGE_FIELDS[:reason]),
          reason_code: text(node, ALLOWANCE_CHARGE_FIELDS[:reason_code]),
          amount: required_decimal(node, ALLOWANCE_CHARGE_FIELDS[:amount], terms[:amount]),
          base_amount: decimal(node, ALLOWANCE_CHARGE_FIELDS[:base_amount], terms[:base_amount]),
          multiplier_factor: decimal(node, ALLOWANCE_CHARGE_FIELDS[:multiplier_factor], terms[:multiplier_factor])
        )
      end

      def build_item(node, tax_node)
        return nil unless node

        Model::Item.new(
          name: text(node, ITEM_FIELDS[:name]),
          description: text(node, ITEM_FIELDS[:description]),
          sellers_identifier: text(node, ITEM_FIELDS[:sellers_identifier]),
          buyers_identifier: text(node, ITEM_FIELDS[:buyers_identifier]),
          standard_identifier: build_identifier(node.at_xpath(ITEM_FIELDS[:standard_identifier], NS)),
          classifications: node.xpath(ITEM_FIELDS[:classifications], NS).map { |element| build_classification(element) },
          origin_country_code: text(node, ITEM_FIELDS[:origin_country_code]),
          item_attributes: node.xpath(ITEM_ATTRIBUTE, NS).map { |element| build_item_attribute(element) },
          tax_category: tax_node ? text(tax_node, ITEM_TAX_FIELDS[:tax_category]) : nil,
          tax_percent: decimal(tax_node, ITEM_TAX_FIELDS[:tax_percent], "BT-152")
        )
      end

      # BT-158 with its scheme (BT-158-1) and scheme version (BT-158-2)
      def build_classification(element)
        Model::Identifier.new(value: element.text, scheme: element["listID"], scheme_version: element["listVersionID"])
      end

      def build_item_attribute(node)
        Model::ItemAttribute.new(
          name: text(node, ITEM_ATTRIBUTE_FIELDS[:name]),
          value: text(node, ITEM_ATTRIBUTE_FIELDS[:value])
        )
      end

      def build_price(node, gross_node)
        return nil unless node

        Model::Price.new(
          amount: required_decimal(node, PRICE_FIELDS[:amount], "BT-146"),
          gross_amount: decimal(gross_node, GROSS_PRICE_FIELDS[:gross_amount], "BT-148"),
          discount_amount: decimal(gross_node, GROSS_PRICE_FIELDS[:discount_amount], "BT-147"),
          base_quantity: base_quantity(node, gross_node),
          base_quantity_unit_code: base_quantity_unit_code(node, gross_node)
        )
      end

      # EN 16931 has one base quantity (BT-149) for the net and the gross
      # price, CII has a place at each. Reads both, so that an invalid one
      # is rejected at either place. Two that differ as decimals contradict
      # each other; no validator reports that outside XRechnung (BR-TMP-3)
      def base_quantity(net_node, gross_node)
        xpath = PRICE_FIELDS[:base_quantity]
        net = decimal(net_node, xpath, "BT-149")
        gross = decimal(gross_node, xpath, "BT-149")
        if net && gross && net != gross
          raise price_conflict("BT-149", text(net_node, xpath), text(gross_node, xpath))
        end

        net || gross
      end

      # The unit code (BT-150) of the base quantity, read apart from the
      # quantity: it may be at one price while the quantity is at both
      def base_quantity_unit_code(net_node, gross_node)
        xpath = PRICE_FIELDS[:base_quantity_unit_code]
        net = text(net_node, xpath)
        gross = gross_node && text(gross_node, xpath)
        raise price_conflict("BT-150", net, gross) if net && gross && net != gross

        net || gross
      end

      def price_conflict(business_term, net, gross)
        ConflictingValueError.new(business_term, "the net price" => net, "the gross price" => gross)
      end

      def build_preceding_invoices(settlement_node)
        settlement_node.xpath(PRECEDING_INVOICE, NS).map do |node|
          Model::PrecedingInvoice.new(
            number: text(node, PRECEDING_INVOICE_FIELDS[:number]),
            issue_date: date(node, PRECEDING_INVOICE_FIELDS[:issue_date], "BT-26")
          )
        end
      end

      def build_additional_documents(agreement_node)
        agreement_node.xpath(ADDITIONAL_DOCUMENT, NS).map do |node|
          binary = node.at_xpath(ADDITIONAL_DOCUMENT_FIELDS[:content], NS)
          Model::AdditionalDocument.new(
            id: text(node, ADDITIONAL_DOCUMENT_FIELDS[:id]),
            description: text(node, ADDITIONAL_DOCUMENT_FIELDS[:description]),
            external_uri: text(node, ADDITIONAL_DOCUMENT_FIELDS[:external_uri]),
            content: parse_base64(simple_text(binary, "BT-125"), "BT-125"),
            mime_code: binary&.[]("mimeCode"),
            filename: binary&.[]("filename")
          )
        end
      end

      def build_allowance_charges(settlement_node)
        settlement_node.xpath(ALLOWANCE_CHARGE, NS).map do |node|
          charge = charge?(node)
          terms = charge ? Model::AllowanceCharge::CHARGE_TERMS : Model::AllowanceCharge::ALLOWANCE_TERMS
          Model::AllowanceCharge.new(
            charge_indicator: charge,
            reason: text(node, ALLOWANCE_CHARGE_FIELDS[:reason]),
            reason_code: text(node, ALLOWANCE_CHARGE_FIELDS[:reason_code]),
            amount: required_decimal(node, ALLOWANCE_CHARGE_FIELDS[:amount], terms[:amount]),
            base_amount: decimal(node, ALLOWANCE_CHARGE_FIELDS[:base_amount], terms[:base_amount]),
            multiplier_factor: decimal(node, ALLOWANCE_CHARGE_FIELDS[:multiplier_factor], terms[:multiplier_factor]),
            tax_category_code: text(node, ALLOWANCE_CHARGE_FIELDS[:tax_category_code]),
            tax_percent: decimal(node, ALLOWANCE_CHARGE_FIELDS[:tax_percent], terms[:tax_percent])
          )
        end
      end

      def namespaces
        NS
      end

      def charge?(node, term = Model::AllowanceCharge::INDICATOR_TERM)
        parse_required_boolean(value(node, ALLOWANCE_CHARGE_FIELDS[:charge_indicator], term), term)
      end

      # Reads the DateTimeString at +xpath+ below +node+. EN 16931 allows only
      # format 102 (CCYYMMDD); a missing format attribute is taken as 102.
      def date(node, xpath, business_term)
        element = node&.at_xpath(xpath, NS)
        return nil unless element

        format = element["format"]
        if format && format != DATE_FORMAT
          shown = InvalidValueError.shorten(format).inspect
          raise InvalidValueError.new(business_term, element.text,
            "date in format #{DATE_FORMAT} (format attribute is #{shown})")
        end

        parse_date_102(simple_text(element, business_term), business_term)
      end

      def required_date(node, xpath, business_term)
        date(node, xpath, business_term) || raise(MissingValueError.new(business_term))
      end
    end
  end
end
