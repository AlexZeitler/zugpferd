require "nokogiri"
require "date"
require "bigdecimal"
require_relative "mapping"
require_relative "../value_parser"
require_relative "../xml_input"

module Zugpferd
  module UBL
    # Reads UBL 2.1 Invoice or Credit Note XML into the appropriate model class:
    # {Model::CreditNote} for a <CreditNote>, otherwise the class for the type
    # code (BT-3) as in {Model::DocumentTypes}.
    #
    # @example
    #   doc = Zugpferd::UBL::Reader.new.read(File.read("invoice.xml"))
    #
    # @example A document parsed with the caller's own options
    #   document = Nokogiri::XML(File.read("invoice.xml"), nil, nil, parse_options)
    #   doc = Zugpferd::UBL::Reader.new.read(document)
    class Reader
      include Mapping
      include ValueParser
      include XmlInput

      # Reads a UBL 2.1 Invoice or Credit Note.
      #
      # A +Nokogiri::XML::Document+ is read as it is, so the caller decides on
      # the parse options, e.g. +HUGE+ for an embedded attachment above 10 MB.
      # The document is neither parsed again nor modified. Any other input,
      # such as a String, an open file or the +Pathname+ of a file, is handed
      # to Nokogiri and parsed strictly with the default limits of libxml2.
      #
      # @param xml [String, IO, Pathname, Nokogiri::XML::Document] valid UBL 2.1 Invoice or Credit Note XML,
      #   or a document parsed from it
      # @return [Model::BillingDocument]
      # @raise [Nokogiri::XML::SyntaxError] if +xml+ is not a document and is not well-formed XML
      # @raise [ArgumentError] if +xml+ is a document without a root element, or an HTML document
      # @raise [Zugpferd::InvalidValueError] if a decimal is not an xsd:decimal or has more than
      #   {Zugpferd::ValueParser::MAX_DIGITS} digits, a date is not an xsd:date, a charge indicator
      #   is not an xsd:boolean, or an attached document is not valid xsd:base64Binary
      # @raise [Zugpferd::MissingValueError] if a mandatory amount, quantity or charge indicator is missing
      def read(xml)
        root = root_element(xml)
        @credit_note = root.name == "CreditNote"
        @ns = @credit_note ? CN_NS : NS
        build_invoice(root)
      end

      private

      def build_invoice(root)
        type_code_element = @credit_note ? "cbc:CreditNoteTypeCode" : INVOICE[:type_code]
        line_element = @credit_note ? "cac:CreditNoteLine" : INVOICE_LINE
        due_date_element = @credit_note ? CREDIT_NOTE_DUE_DATE : INVOICE[:due_date]

        # A <CreditNote> stays a credit note; in an <Invoice> the type code
        # decides, as in CII
        model_class = @credit_note ? Model::CreditNote : Model::DocumentTypes.class_for(text(root, type_code_element))

        delivery_node = root.at_xpath(DELIVERY, @ns)
        period_node = root.at_xpath(INVOICE_PERIOD, @ns)
        currency_code = text(root, INVOICE[:currency_code])
        tax_currency_code = text(root, INVOICE[:tax_currency_code])

        model_class.new(
          number: text(root, INVOICE[:number]),
          issue_date: required_date(root, INVOICE[:issue_date], "BT-2"),
          due_date: date(root, due_date_element, "BT-9"),
          delivery_date: date(delivery_node, DELIVERY_DATE, "BT-72"),
          deliver_to_address: build_deliver_to_address(delivery_node),
          invoicing_period_start_date: date(period_node, INVOICE_PERIOD_FIELDS[:start_date], "BT-73"),
          invoicing_period_end_date: date(period_node, INVOICE_PERIOD_FIELDS[:end_date], "BT-74"),
          type_code: text(root, type_code_element),
          currency_code: currency_code,
          tax_currency_code: tax_currency_code,
          buyer_reference: text(root, INVOICE[:buyer_reference]),
          buyer_accounting_reference: text(root, INVOICE[:buyer_accounting_reference]),
          purchase_order_reference: purchase_order_reference(root),
          seller_order_reference: text(root, SALES_ORDER_REFERENCE),
          contract_reference: text(root, CONTRACT_REFERENCE),
          project_reference: text(root, @credit_note ? CREDIT_NOTE_PROJECT_REFERENCE : PROJECT_REFERENCE),
          customization_id: text(root, INVOICE[:customization_id]),
          profile_id: text(root, INVOICE[:profile_id]),
          note: text(root, INVOICE[:note]),
          payment_terms: text(root, PAYMENT_TERMS_NOTE),
          seller: build_seller(root.at_xpath(SELLER, @ns)),
          buyer: build_buyer(root.at_xpath(BUYER, @ns)),
          line_items: root.xpath(line_element, @ns).map { |n| build_line_item(n) },
          allowance_charges: root.xpath(ALLOWANCE_CHARGE, @ns).map { |n| build_allowance_charge(n) },
          preceding_invoices: root.xpath(PRECEDING_INVOICE, @ns).map { |n| build_preceding_invoice(n) },
          additional_documents: root.xpath(ADDITIONAL_DOCUMENT, @ns).map { |n| build_additional_document(n) },
          tax_breakdown: build_tax_breakdown(root.xpath(TAX_TOTAL, @ns), currency_code, tax_currency_code),
          monetary_totals: build_monetary_totals(root.at_xpath(MONETARY_TOTAL, @ns)),
          payment_instructions: build_payment_instructions(root),
        )
      end

      def build_seller(node)
        return nil unless node

        Model::Seller.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifiers: node.xpath(PARTY[:seller_identifiers], @ns).map { |element| build_identifier(element) },
          legal_registration_id: text(node, PARTY[:legal_registration_id]),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          tax_registration_identifier: text(node, PARTY[:tax_registration_identifier]),
          legal_form: text(node, PARTY[:legal_form]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], @ns)),
          postal_address: build_party_address(node, Model::SellerAddress),
          contact: build_party_contact(node, Model::SellerContact),
        )
      end

      def build_buyer(node)
        return nil unless node

        Model::Buyer.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifier: build_identifier(node.at_xpath(PARTY[:identifiers], @ns)),
          legal_registration_id: text(node, PARTY[:legal_registration_id]),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], @ns)),
          postal_address: build_party_address(node, Model::BuyerAddress),
          contact: build_party_contact(node, Model::BuyerContact),
        )
      end

      def build_identifier(element)
        Model::Identifier.new(value: element.text, scheme: element["schemeID"]) if element
      end

      def build_party_address(party_node, address_class)
        addr_node = party_node.at_xpath(POSTAL_ADDRESS, @ns)
        build_address(addr_node, address_class) if addr_node
      end

      def build_party_contact(party_node, contact_class)
        contact_node = party_node.at_xpath(CONTACT, @ns)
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
          country_subdivision: text(node, ADDRESS[:country_subdivision]),
        )
      end

      def build_deliver_to_address(delivery_node)
        addr_node = delivery_node&.at_xpath(DELIVER_TO_ADDRESS, @ns)
        build_address(addr_node, Model::DeliverToAddress) if addr_node
      end

      def build_contact(node, contact_class)
        contact_class.new(
          name: text(node, CONTACT_FIELDS[:name]),
          telephone: text(node, CONTACT_FIELDS[:telephone]),
          email: text(node, CONTACT_FIELDS[:email]),
        )
      end

      def build_payment_instructions(root)
        means_node = root.at_xpath(PAYMENT_MEANS, @ns)
        return nil unless means_node

        creditor_ref = text(root, "#{SELLER}/#{CREDITOR_REFERENCE}")

        Model::PaymentInstructions.new(
          payment_means_code: text(means_node, PAYMENT[:payment_means_code]),
          payment_id: text(means_node, PAYMENT[:payment_id]),
          account_id: text(means_node, PAYMENT[:account_id]),
          account_name: text(means_node, PAYMENT[:account_name]),
          payment_service_provider_id: text(means_node, PAYMENT[:payment_service_provider_id]),
          card_account_id: text(means_node, PAYMENT[:card_account_id]),
          card_network_id: text(means_node, PAYMENT[:card_network_id]),
          card_holder_name: text(means_node, PAYMENT[:card_holder_name]),
          mandate_reference: text(means_node, PAYMENT[:mandate_reference]),
          debited_account_id: text(means_node, PAYMENT[:debited_account_id]),
          creditor_reference_id: creditor_ref,
        )
      end

      def build_tax_breakdown(tax_totals, currency_code, tax_currency_code)
        return nil if tax_totals.empty?

        node = invoice_tax_total(tax_totals, currency_code, tax_currency_code)
        # BT-110 is mandatory; BT-111 alone must not be read in its place
        raise MissingValueError.new("BT-110") unless node

        breakdown = Model::TaxBreakdown.new(
          tax_amount: required_decimal(node, TAX_TOTAL_AMOUNT, "BT-110"),
          currency_code: tax_total_currency(node),
        )

        if tax_currency_code
          other = tax_totals.find { |n| !n.equal?(node) && tax_total_currency(n) == tax_currency_code }
          breakdown.tax_amount_in_tax_currency = decimal(other, TAX_TOTAL_AMOUNT, "BT-111") if other
        end

        breakdown.subtotals = node.xpath(TAX_SUBTOTAL, @ns).map do |sub|
          sub_currency = sub.at_xpath("cbc:TaxableAmount/@currencyID", @ns)&.text
          Model::TaxSubtotal.new(
            taxable_amount: required_decimal(sub, TAX[:taxable_amount], "BT-116"),
            tax_amount: required_decimal(sub, TAX[:tax_amount], "BT-117"),
            category_code: text(sub, TAX[:category_code]),
            percent: decimal(sub, TAX[:percent], "BT-119"),
            currency_code: sub_currency,
            exemption_reason: text(sub, TAX[:exemption_reason]),
            exemption_reason_code: text(sub, TAX[:exemption_reason_code]),
          )
        end

        breakdown
      end

      # The cac:TaxTotal with BT-110, or nil if there is none. With a VAT
      # accounting currency (BT-6) there is a second one with BT-111, in
      # either order. If any is in the document currency (BT-5), BT-110 is
      # among those: the one with the VAT breakdown, else the first. BT-5 may
      # equal BT-6, so a total in BT-6 is not excluded there. Without one in
      # BT-5 (currencyID missing), BT-110 is the one with the VAT breakdown,
      # else the first that is not in BT-6. A lone total in BT-6 without
      # breakdown is BT-111, so there is no BT-110.
      def invoice_tax_total(tax_totals, currency_code, tax_currency_code)
        with_breakdown = ->(n) { n.at_xpath(TAX_SUBTOTAL, @ns) }

        in_document_currency = tax_totals.select { |n| tax_total_currency(n) == currency_code }
        unless in_document_currency.empty?
          return in_document_currency.find(&with_breakdown) || in_document_currency.first
        end

        tax_totals.find(&with_breakdown) ||
          tax_totals.find { |n| tax_currency_code.nil? || tax_total_currency(n) != tax_currency_code }
      end

      def tax_total_currency(node)
        node.at_xpath("#{TAX_TOTAL_AMOUNT}/@currencyID", @ns)&.text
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
          payable_amount: required_decimal(node, TOTALS[:payable_amount], "BT-115"),
        )
      end

      def build_line_item(node)
        item_node = node.at_xpath(ITEM, @ns)
        price_node = node.at_xpath(PRICE, @ns)
        period_node = node.at_xpath(LINE_PERIOD, @ns)

        object_identifier = node.at_xpath(LINE_OBJECT_IDENTIFIER, @ns)
        quantity_element = @credit_note ? "cbc:CreditedQuantity" : LINE[:invoiced_quantity]
        unit_code_element = @credit_note ? "cbc:CreditedQuantity/@unitCode" : LINE[:unit_code]

        Model::LineItem.new(
          id: text(node, LINE[:id]),
          invoiced_quantity: required_decimal(node, quantity_element, "BT-129"),
          unit_code: node.at_xpath(unit_code_element, @ns)&.text,
          line_extension_amount: required_decimal(node, LINE[:line_extension_amount], "BT-131"),
          note: text(node, LINE[:note]),
          object_identifier: object_identifier&.text,
          object_identifier_scheme: object_identifier&.[]("schemeID"),
          period_start_date: date(period_node, LINE_PERIOD_FIELDS[:start_date], "BT-134"),
          period_end_date: date(period_node, LINE_PERIOD_FIELDS[:end_date], "BT-135"),
          allowance_charges: node.xpath(LINE_ALLOWANCE_CHARGE, @ns).map { |n| build_line_allowance_charge(n) },
          item: build_item(item_node),
          price: build_price(price_node),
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
          multiplier_factor: decimal(node, ALLOWANCE_CHARGE_FIELDS[:multiplier_factor], terms[:multiplier_factor]),
        )
      end

      def build_item(node)
        return nil unless node

        Model::Item.new(
          name: text(node, ITEM_FIELDS[:name]),
          description: text(node, ITEM_FIELDS[:description]),
          sellers_identifier: text(node, ITEM_FIELDS[:sellers_identifier]),
          tax_category: text(node, ITEM_FIELDS[:tax_category]),
          tax_percent: decimal(node, ITEM_FIELDS[:tax_percent], "BT-152"),
        )
      end

      def build_price(node)
        return nil unless node

        Model::Price.new(
          amount: required_decimal(node, PRICE_FIELDS[:amount], "BT-146"),
          base_quantity: decimal(node, PRICE_FIELDS[:base_quantity], "BT-149"),
          base_quantity_unit_code: node.at_xpath(PRICE_FIELDS[:base_quantity_unit_code], @ns)&.text,
        )
      end

      def build_preceding_invoice(node)
        Model::PrecedingInvoice.new(
          number: text(node, PRECEDING_INVOICE_FIELDS[:number]),
          issue_date: date(node, PRECEDING_INVOICE_FIELDS[:issue_date], "BT-26"),
        )
      end

      def build_additional_document(node)
        binary = node.at_xpath(ADDITIONAL_DOCUMENT_FIELDS[:content], @ns)
        Model::AdditionalDocument.new(
          id: text(node, ADDITIONAL_DOCUMENT_FIELDS[:id]),
          description: text(node, ADDITIONAL_DOCUMENT_FIELDS[:description]),
          external_uri: text(node, ADDITIONAL_DOCUMENT_FIELDS[:external_uri]),
          content: parse_base64(simple_text(binary, "BT-125"), "BT-125"),
          mime_code: binary&.[]("mimeCode"),
          filename: binary&.[]("filename"),
        )
      end

      def build_allowance_charge(node)
        currency = node.at_xpath("cbc:Amount/@currencyID", @ns)&.text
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
          tax_percent: decimal(node, ALLOWANCE_CHARGE_FIELDS[:tax_percent], terms[:tax_percent]),
          currency_code: currency,
        )
      end

      def purchase_order_reference(root)
        ref = text(root, ORDER_REFERENCE)
        ref unless ref == ORDER_REFERENCE_NOT_APPLICABLE
      end

      # Invoice or credit note namespaces, as set by {#read}
      def namespaces
        @ns
      end

      def charge?(node, term = Model::AllowanceCharge::INDICATOR_TERM)
        parse_required_boolean(value(node, ALLOWANCE_CHARGE_FIELDS[:charge_indicator], term), term)
      end

      def date(node, xpath, business_term)
        parse_xsd_date(value(node, xpath, business_term), business_term)
      end

      def required_date(node, xpath, business_term)
        date(node, xpath, business_term) || raise(MissingValueError.new(business_term))
      end
    end
  end
end
