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
      # @raise [DoctypeError] if +xml+ has a document type declaration
      # @raise [ArgumentError] if +xml+ is a document without a root element, or an HTML document
      # @raise [Zugpferd::InvalidValueError] if a decimal is not an xsd:decimal or has more than
      #   {Zugpferd::ValueParser::MAX_DIGITS} digits, a date is not an xsd:date, a charge indicator
      #   is not an xsd:boolean, or an attached document is not valid xsd:base64Binary
      # @raise [Zugpferd::MissingValueError] if a mandatory amount, quantity or charge indicator is missing
      def read(xml)
        root = XmlInput.root(xml)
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
          delivery: build_delivery(delivery_node, period_node),
          type_code: text(root, type_code_element),
          currency_code: currency_code,
          tax_currency_code: tax_currency_code,
          tax_point_date: date(root, INVOICE[:tax_point_date], "BT-7"),
          tax_point_date_code: text(root, TAX_POINT_DATE_CODE),
          buyer_reference: text(root, INVOICE[:buyer_reference]),
          buyer_accounting_reference: text(root, INVOICE[:buyer_accounting_reference]),
          purchase_order_reference: purchase_order_reference(root),
          seller_order_reference: text(root, SALES_ORDER_REFERENCE),
          receiving_advice_reference: text(root, RECEIVING_ADVICE_REFERENCE),
          despatch_advice_reference: text(root, DESPATCH_ADVICE_REFERENCE),
          tender_or_lot_reference: text(root, TENDER_OR_LOT_REFERENCE),
          invoiced_object_identifier: build_identifier(root.at_xpath(INVOICED_OBJECT_IDENTIFIER, @ns)),
          contract_reference: text(root, CONTRACT_REFERENCE),
          project_reference: text(root, @credit_note ? CREDIT_NOTE_PROJECT_REFERENCE : PROJECT_REFERENCE),
          customization_id: text(root, INVOICE[:customization_id]),
          profile_id: text(root, INVOICE[:profile_id]),
          notes: root.xpath(NOTE, @ns).map { |element| build_note(element) },
          payment_terms: text(root, PAYMENT_TERMS_NOTE),
          seller: build_seller(root.at_xpath(SELLER, @ns)),
          buyer: build_buyer(root.at_xpath(BUYER, @ns)),
          payee: build_payee(root.at_xpath(PAYEE, @ns)),
          seller_tax_representative: build_tax_representative(root.at_xpath(TAX_REPRESENTATIVE, @ns)),
          line_items: root.xpath(line_element, @ns).map { |n| build_line_item(n) },
          allowance_charges: root.xpath(ALLOWANCE_CHARGE, @ns).map { |n| build_allowance_charge(n) },
          preceding_invoices: root.xpath(PRECEDING_INVOICE, @ns).map { |n| build_preceding_invoice(n) },
          additional_documents: root.xpath(ADDITIONAL_DOCUMENT, @ns).map { |n| build_additional_document(n) },
          tax_breakdown: build_tax_breakdown(root.xpath(TAX_TOTAL, @ns), currency_code, tax_currency_code),
          monetary_totals: build_monetary_totals(root.at_xpath(MONETARY_TOTAL, @ns)),
          payment_instructions: build_payment_instructions(root)
        )
      end

      def build_seller(node)
        return nil unless node

        Model::Seller.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifiers: node.xpath(PARTY[:seller_identifiers], @ns).map { |element| build_identifier(element) },
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], @ns)),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          tax_registration_identifier: text(node, PARTY[:tax_registration_identifier]),
          legal_form: text(node, PARTY[:legal_form]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], @ns)),
          postal_address: build_party_address(node, Model::SellerAddress),
          contact: build_party_contact(node, Model::SellerContact)
        )
      end

      def build_buyer(node)
        return nil unless node

        Model::Buyer.new(
          name: text(node, PARTY[:name]),
          trading_name: text(node, PARTY[:trading_name]),
          identifier: build_identifier(node.at_xpath(PARTY[:identifiers], @ns)),
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], @ns)),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          electronic_address: build_identifier(node.at_xpath(PARTY[:electronic_address], @ns)),
          postal_address: build_party_address(node, Model::BuyerAddress),
          contact: build_party_contact(node, Model::BuyerContact)
        )
      end

      # BT-59 to BT-61. The payee identifier (BT-60) is the first one that is
      # not the creditor identifier (BT-90), as for the seller (BT-29)
      def build_payee(node)
        return nil unless node

        Model::Payee.new(
          name: text(node, PARTY[:party_name]),
          identifier: build_identifier(node.at_xpath(PARTY[:seller_identifiers], @ns)),
          legal_registration_id: build_identifier(node.at_xpath(PARTY[:legal_registration_id], @ns))
        )
      end

      # BT-62, BT-63 and BG-12
      def build_tax_representative(node)
        return nil unless node

        Model::SellerTaxRepresentative.new(
          name: text(node, PARTY[:party_name]),
          vat_identifier: text(node, PARTY[:vat_identifier]),
          postal_address: build_party_address(node, Model::SellerTaxRepresentativeAddress)
        )
      end

      def build_identifier(element)
        Model::Identifier.new(value: element.text, scheme: element["schemeID"]) if element
      end

      # "#AAI#text" is the note "text" with the subject code AAI, see NOTE_SUBJECT_CODE
      def build_note(element)
        content = element.text
        match = NOTE_SUBJECT_CODE.match(content)
        return Model::InvoiceNote.new(content: content) unless match

        Model::InvoiceNote.new(content: match.post_match, subject_code: match[1])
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
          country_subdivision: text(node, ADDRESS[:country_subdivision])
        )
      end

      # BG-13, with the invoicing period (BG-14) from cac:InvoicePeriod; nil
      # without any of its terms
      def build_delivery(delivery_node, period_node)
        terms = {invoicing_period: build_invoicing_period(period_node)}
        if delivery_node
          terms.merge!(
            party_name: text(delivery_node, DELIVER_TO_PARTY_NAME),
            location_identifier: build_identifier(delivery_node.at_xpath(DELIVER_TO_LOCATION, @ns)),
            actual_delivery_date: date(delivery_node, DELIVERY_DATE, "BT-72"),
            deliver_to_address: build_deliver_to_address(delivery_node)
          )
        end
        Model::Delivery.new(**terms) unless terms.values.all?(&:nil?)
      end

      # nil without a start and an end date, e.g. for a cac:InvoicePeriod
      # with only the VAT point date code (BT-8)
      def build_invoicing_period(node)
        start_date = date(node, INVOICE_PERIOD_FIELDS[:start_date], "BT-73")
        end_date = date(node, INVOICE_PERIOD_FIELDS[:end_date], "BT-74")
        Model::InvoicingPeriod.new(start_date: start_date, end_date: end_date) if start_date || end_date
      end

      def build_deliver_to_address(delivery_node)
        addr_node = delivery_node.at_xpath(DELIVER_TO_ADDRESS, @ns)
        build_address(addr_node, Model::DeliverToAddress) if addr_node
      end

      def build_contact(node, contact_class)
        contact_class.new(
          name: text(node, CONTACT_FIELDS[:name]),
          telephone: text(node, CONTACT_FIELDS[:telephone]),
          email: text(node, CONTACT_FIELDS[:email])
        )
      end

      # BG-16 from every cac:PaymentMeans, see PAYMENT_MEANS
      def build_payment_instructions(root)
        means_nodes = root.xpath(PAYMENT_MEANS, @ns)
        return nil if means_nodes.empty?

        payment = ->(field) { text(root, "#{PAYMENT_MEANS}/#{PAYMENT.fetch(field)}") }

        Model::PaymentInstructions.new(
          payment_means_code: payment.call(:payment_means_code),
          payment_means_text: payment.call(:payment_means_text),
          payment_id: payment.call(:payment_id),
          credit_transfers: means_nodes.filter_map { |node| build_credit_transfer(node.at_xpath(CREDIT_TRANSFER, @ns)) },
          payment_card: build_payment_card(root.at_xpath("#{PAYMENT_MEANS}/#{PAYMENT_CARD}", @ns)),
          direct_debit: build_direct_debit(root)
        )
      end

      # BG-18, nil without any of its values
      def build_payment_card(node)
        return nil unless node

        terms = PAYMENT_CARD_FIELDS.transform_values { |xpath| text(node, xpath) }
        Model::PaymentCard.new(**terms) unless terms.values.all?(&:nil?)
      end

      # BG-19 from the first cac:PaymentMandate and the creditor identifier
      # (BT-90) of seller or payee, see CREDITOR_REFERENCE; nil without any
      # of its values
      def build_direct_debit(root)
        mandate = root.at_xpath("#{PAYMENT_MEANS}/#{DIRECT_DEBIT}", @ns)
        terms = DIRECT_DEBIT_FIELDS.transform_values { |xpath| mandate && text(mandate, xpath) }
        terms[:creditor_reference_id] = text(root, "#{SELLER}/#{CREDITOR_REFERENCE} | #{PAYEE}/#{CREDITOR_REFERENCE}")
        Model::DirectDebit.new(**terms) unless terms.values.all?(&:nil?)
      end

      def build_credit_transfer(node)
        return nil unless node

        Model::CreditTransfer.new(
          account_id: text(node, CREDIT_TRANSFER_FIELDS[:account_id]),
          account_name: text(node, CREDIT_TRANSFER_FIELDS[:account_name]),
          payment_service_provider_id: text(node, CREDIT_TRANSFER_FIELDS[:payment_service_provider_id])
        )
      end

      def build_tax_breakdown(tax_totals, currency_code, tax_currency_code)
        return nil if tax_totals.empty?

        node = invoice_tax_total(tax_totals, currency_code, tax_currency_code)
        # BT-110 is mandatory; BT-111 alone must not be read in its place
        raise MissingValueError.new("BT-110") unless node

        breakdown = Model::TaxBreakdown.new(
          tax_amount: required_decimal(node, TAX_TOTAL_AMOUNT, "BT-110"),
          currency_code: tax_total_currency(node)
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
            exemption_reason_code: text(sub, TAX[:exemption_reason_code])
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
          payable_amount: required_decimal(node, TOTALS[:payable_amount], "BT-115")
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
          purchase_order_line_reference: text(node, LINE[:purchase_order_line_reference]),
          buyer_accounting_reference: text(node, LINE[:buyer_accounting_reference]),
          period_start_date: date(period_node, LINE_PERIOD_FIELDS[:start_date], "BT-134"),
          period_end_date: date(period_node, LINE_PERIOD_FIELDS[:end_date], "BT-135"),
          allowance_charges: node.xpath(LINE_ALLOWANCE_CHARGE, @ns).map { |n| build_line_allowance_charge(n) },
          item: build_item(item_node),
          price: build_price(price_node)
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

      def build_item(node)
        return nil unless node

        Model::Item.new(
          name: text(node, ITEM_FIELDS[:name]),
          description: text(node, ITEM_FIELDS[:description]),
          sellers_identifier: text(node, ITEM_FIELDS[:sellers_identifier]),
          buyers_identifier: text(node, ITEM_FIELDS[:buyers_identifier]),
          standard_identifier: build_identifier(node.at_xpath(ITEM_FIELDS[:standard_identifier], @ns)),
          classifications: node.xpath(ITEM_FIELDS[:classifications], @ns).map { |element| build_classification(element) },
          origin_country_code: text(node, ITEM_FIELDS[:origin_country_code]),
          item_attributes: node.xpath(ITEM_ATTRIBUTE, @ns).map { |element| build_item_attribute(element) },
          tax_category: text(node, ITEM_FIELDS[:tax_category]),
          tax_percent: decimal(node, ITEM_FIELDS[:tax_percent], "BT-152")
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

      def build_price(node)
        return nil unless node

        discount_node = node.at_xpath(PRICE_DISCOUNT, @ns)
        Model::Price.new(
          amount: required_decimal(node, PRICE_FIELDS[:amount], "BT-146"),
          discount_amount: decimal(discount_node, PRICE_DISCOUNT_FIELDS[:discount_amount], "BT-147"),
          gross_amount: decimal(discount_node, PRICE_DISCOUNT_FIELDS[:gross_amount], "BT-148"),
          base_quantity: decimal(node, PRICE_FIELDS[:base_quantity], "BT-149"),
          base_quantity_unit_code: node.at_xpath(PRICE_FIELDS[:base_quantity_unit_code], @ns)&.text
        )
      end

      def build_preceding_invoice(node)
        Model::PrecedingInvoice.new(
          number: text(node, PRECEDING_INVOICE_FIELDS[:number]),
          issue_date: date(node, PRECEDING_INVOICE_FIELDS[:issue_date], "BT-26")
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
          filename: binary&.[]("filename")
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
          currency_code: currency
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
