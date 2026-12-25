require "nokogiri"
require_relative "mapping"
require_relative "code_lists"
require_relative "../value_formatter"
require_relative "../payment_account_check"
require_relative "../sanitizing_document"

module Zugpferd
  module UBL
    # Writes a billing document to UBL 2.1 Invoice or Credit Note XML.
    #
    # @example
    #   xml = Zugpferd::UBL::Writer.new.write(document)
    class Writer
      include Mapping
      include ValueFormatter
      include PaymentAccountCheck

      # The code lists strict mode checks with, from the CEN Schematron of this syntax
      CODE_LISTS = CodeLists::CODES

      # @param strict [Boolean] raise for what would make the document fail
      #   the Schematron of EN 16931, instead of writing it: amounts with more
      #   than two decimals, as from a calculation with Floats (BR-DEC-01 to
      #   BR-DEC-28), and codes that are not in their code list, such as "Stk"
      #   as a unit code (BR-CL-01 to BR-CL-25, see {CodeLists})
      def initialize(strict: false)
        @strict = strict
      end

      # Serializes a billing document to UBL 2.1 XML. A document whose type
      # code (BT-3) denotes a credit note becomes a <CreditNote>, see
      # {Model::DocumentTypes::CREDIT_NOTE_CODES}; all others an <Invoice>.
      #
      # @param document [Model::BillingDocument] the document to serialize
      # @return [String] UTF-8 encoded XML string
      # @raise [Zugpferd::UnwritableValueError] if a credit note has a due date (BT-9) but
      #   no payment instructions (BG-16), if the payment account name (BT-85) or the
      #   payment service provider identifier (BT-86) comes without the account (BT-84), if
      #   the payment card holder name (BT-88) comes without the card number (BT-87), or if
      #   a seller identifier (BT-29) has the scheme SEPA
      # @raise [Zugpferd::StrictError] with +strict: true+, if an amount has more
      #   than two decimals or a code is not in its code list; it holds every
      #   such value
      def write(document)
        @credit_note = Model::DocumentTypes.credit_note?(document.type_code)
        check_due_date(document)
        check_payment_account(document.payment_instructions, "UBL")
        check_payment_card(document.payment_instructions, "UBL")
        check_seller_identifiers(document)
        @strict_findings = []

        builder = Nokogiri::XML::Builder.new({ encoding: "UTF-8" }, SanitizingDocument.new) do |xml|
          if @credit_note
            xml.CreditNote(xmlns: CN_NS["cn"],
                           "xmlns:cac" => CN_NS["cac"],
                           "xmlns:cbc" => CN_NS["cbc"]) do
              build_document(xml, document)
            end
          else
            xml.Invoice(xmlns: NS["ubl"],
                        "xmlns:cac" => NS["cac"],
                        "xmlns:cbc" => NS["cbc"]) do
              build_document(xml, document)
            end
          end
        end
        raise_strict_findings
        builder.to_xml
      end

      private

      # A credit note has no cbc:DueDate, see {#build_payment_means}
      def check_due_date(doc)
        return unless @credit_note && doc.due_date && doc.payment_instructions.nil?

        raise UnwritableValueError.new("BT-9", syntax: "UBL",
          limit: "a credit note has a place for the due date only in the payment instructions (BG-16), " \
                 "and the document has none",
          ways_out: ["add payment instructions (BG-16) with a payment means code (BT-81)", "write CII"])
      end

      def check_seller_identifiers(doc)
        return unless doc.seller&.identifiers&.any? { |identifier| identifier.scheme == CREDITOR_REFERENCE_SCHEME }

        raise UnwritableValueError.new("BT-29", syntax: "UBL",
          limit: "UBL writes a seller identifier with the scheme #{CREDITOR_REFERENCE_SCHEME} where it writes " \
                 "the bank assigned creditor identifier (BT-90), and a recipient would read it as such",
          ways_out: ["set the creditor identifier as creditor_reference_id of the payment instructions (BG-16)",
                     "write CII"])
      end

      def build_document(xml, doc)
        xml["cbc"].CustomizationID doc.customization_id if doc.customization_id
        xml["cbc"].ProfileID doc.profile_id if doc.profile_id
        xml["cbc"].ID doc.number
        xml["cbc"].IssueDate format_date(doc.issue_date)
        xml["cbc"].DueDate format_date(doc.due_date) if doc.due_date && !@credit_note
        if @credit_note
          xml["cbc"].CreditNoteTypeCode format_code(doc.type_code, "BR-CL-01", "BT-3")
        else
          xml["cbc"].InvoiceTypeCode format_code(doc.type_code, "BR-CL-01", "BT-3")
        end
        xml["cbc"].Note doc.note if doc.note
        xml["cbc"].DocumentCurrencyCode format_code(doc.currency_code, "BR-CL-04", "BT-5")
        xml["cbc"].TaxCurrencyCode format_code(doc.tax_currency_code, "BR-CL-05", "BT-6") if doc.tax_currency_code
        xml["cbc"].AccountingCost doc.buyer_accounting_reference if doc.buyer_accounting_reference
        xml["cbc"].BuyerReference doc.buyer_reference if doc.buyer_reference
        build_invoice_period(xml, doc) if doc.invoicing_period_start_date || doc.invoicing_period_end_date
        build_order_reference(xml, doc) if doc.purchase_order_reference || doc.seller_order_reference
        doc.preceding_invoices.each { |pi| build_preceding_invoice(xml, pi) }

        if doc.contract_reference
          xml["cac"].ContractDocumentReference do
            xml["cbc"].ID doc.contract_reference
          end
        end

        doc.additional_documents.each { |ad| build_additional_document(xml, ad) }

        build_project_reference(xml, doc.project_reference) if doc.project_reference

        build_supplier(xml, doc.seller, doc.payment_instructions) if doc.seller
        build_customer(xml, doc.buyer) if doc.buyer
        build_delivery(xml, doc) if doc.delivery_date || doc.deliver_to_address
        build_payment_means(xml, doc.payment_instructions, doc.due_date) if doc.payment_instructions
        build_payment_terms(xml, doc.payment_terms) if doc.payment_terms
        doc.allowance_charges.each { |ac| build_allowance_charge(xml, ac, doc.currency_code) }
        build_tax_total(xml, doc.tax_breakdown, doc.currency_code) if doc.tax_breakdown
        build_tax_currency_total(xml, doc) if doc.tax_currency_code && doc.tax_breakdown&.tax_amount_in_tax_currency
        build_monetary_total(xml, doc.monetary_totals, doc.currency_code) if doc.monetary_totals
        doc.line_items.each { |li| build_line(xml, li, doc.currency_code) }
      end

      # xsd:date. A Time, as from a timestamp column, is written as its day
      def format_date(date)
        date.respond_to?(:strftime) ? date.strftime("%Y-%m-%d") : date.to_s
      end

      def build_supplier(xml, seller, payment_instructions = nil)
        xml["cac"].AccountingSupplierParty do
          build_party(xml, seller, seller.identifiers,
            creditor_reference_id: payment_instructions&.creditor_reference_id, seller: true)
        end
      end

      def build_customer(xml, buyer)
        xml["cac"].AccountingCustomerParty do
          build_party(xml, buyer, [buyer.identifier].compact)
        end
      end

      # Seller-only terms are written only for the seller
      def build_party(xml, party, identifiers, creditor_reference_id: nil, seller: false)
        xml["cac"].Party do
          build_identifier(xml, "EndpointID", party.electronic_address, "BR-CL-25", seller ? "BT-34-1" : "BT-49-1") if party.electronic_address

          identifiers.each do |identifier|
            xml["cac"].PartyIdentification do
              build_identifier(xml, "ID", identifier, "BR-CL-10", seller ? "BT-29-1" : "BT-46-1")
            end
          end

          if creditor_reference_id
            xml["cac"].PartyIdentification do
              xml["cbc"].ID(creditor_reference_id, schemeID: CREDITOR_REFERENCE_SCHEME)
            end
          end

          if party.trading_name
            xml["cac"].PartyName do
              xml["cbc"].Name party.trading_name
            end
          end

          build_postal_address(xml, party.postal_address, seller ? "BT-40" : "BT-55") if party.postal_address

          if party.vat_identifier
            xml["cac"].PartyTaxScheme do
              xml["cbc"].CompanyID party.vat_identifier
              xml["cac"].TaxScheme do
                xml["cbc"].ID "VAT"
              end
            end
          end

          if seller && party.tax_registration_identifier
            xml["cac"].PartyTaxScheme do
              xml["cbc"].CompanyID party.tax_registration_identifier
              xml["cac"].TaxScheme do
                xml["cbc"].ID "FC"
              end
            end
          end

          xml["cac"].PartyLegalEntity do
            xml["cbc"].RegistrationName party.name
            xml["cbc"].CompanyID party.legal_registration_id if party.legal_registration_id
            xml["cbc"].CompanyLegalForm party.legal_form if seller && party.legal_form
          end

          build_contact(xml, party.contact) if party.contact
        end
      end

      # The scheme is checked against the code list of +rule+ in strict mode
      def build_identifier(xml, element_name, identifier, rule, scheme_term)
        attrs = {}
        attrs[:schemeID] = format_code(identifier.scheme, rule, scheme_term) if identifier.scheme
        xml["cbc"].send(element_name, identifier.value, attrs)
      end

      def build_postal_address(xml, addr, country_term)
        xml["cac"].PostalAddress do
          build_address_fields(xml, addr, country_term)
        end
      end

      def build_address_fields(xml, addr, country_term)
        # Order as in the XSD
        xml["cbc"].StreetName addr.street_name if addr.street_name
        xml["cbc"].AdditionalStreetName addr.additional_street_name if addr.additional_street_name
        xml["cbc"].CityName addr.city_name if addr.city_name
        xml["cbc"].PostalZone addr.postal_zone if addr.postal_zone
        xml["cbc"].CountrySubentity addr.country_subdivision if addr.country_subdivision
        if addr.address_line_3
          xml["cac"].AddressLine do
            xml["cbc"].Line addr.address_line_3
          end
        end
        xml["cac"].Country do
          xml["cbc"].IdentificationCode format_code(addr.country_code, "BR-CL-14", country_term)
        end
      end

      def build_contact(xml, contact)
        xml["cac"].Contact do
          xml["cbc"].Name contact.name if contact.name
          xml["cbc"].Telephone contact.telephone if contact.telephone
          xml["cbc"].ElectronicMail contact.email if contact.email
        end
      end

      def build_invoice_period(xml, doc)
        xml["cac"].InvoicePeriod do
          xml["cbc"].StartDate format_date(doc.invoicing_period_start_date) if doc.invoicing_period_start_date
          xml["cbc"].EndDate format_date(doc.invoicing_period_end_date) if doc.invoicing_period_end_date
        end
      end

      def build_project_reference(xml, project_reference)
        if @credit_note
          xml["cac"].AdditionalDocumentReference do
            xml["cbc"].ID project_reference
            xml["cbc"].DocumentTypeCode PROJECT_REFERENCE_TYPE_CODE
          end
        else
          xml["cac"].ProjectReference do
            xml["cbc"].ID project_reference
          end
        end
      end

      def build_additional_document(xml, ad)
        xml["cac"].AdditionalDocumentReference do
          xml["cbc"].ID ad.id
          xml["cbc"].DocumentDescription ad.description if ad.description
          if ad.content || ad.external_uri
            xml["cac"].Attachment do
              if ad.content
                attrs = {}
                attrs[:mimeCode] = format_code(ad.mime_code, "BR-CL-24", "BT-125-1") if ad.mime_code
                attrs[:filename] = ad.filename if ad.filename
                xml["cbc"].EmbeddedDocumentBinaryObject([ad.content].pack("m0"), attrs)
              end
              if ad.external_uri
                xml["cac"].ExternalReference do
                  xml["cbc"].URI ad.external_uri
                end
              end
            end
          end
        end
      end

      def build_order_reference(xml, doc)
        xml["cac"].OrderReference do
          xml["cbc"].ID doc.purchase_order_reference || ORDER_REFERENCE_NOT_APPLICABLE
          xml["cbc"].SalesOrderID doc.seller_order_reference if doc.seller_order_reference
        end
      end

      def build_preceding_invoice(xml, preceding)
        xml["cac"].BillingReference do
          xml["cac"].InvoiceDocumentReference do
            xml["cbc"].ID preceding.number
            xml["cbc"].IssueDate format_date(preceding.issue_date) if preceding.issue_date
          end
        end
      end

      def build_delivery(xml, doc)
        xml["cac"].Delivery do
          xml["cbc"].ActualDeliveryDate format_date(doc.delivery_date) if doc.delivery_date
          if doc.deliver_to_address
            xml["cac"].DeliveryLocation do
              xml["cac"].Address do
                build_address_fields(xml, doc.deliver_to_address, "BT-80")
              end
            end
          end
        end
      end

      # A credit note has no cbc:DueDate, BT-9 is written as PaymentDueDate instead.
      def build_payment_means(xml, payment, due_date = nil)
        xml["cac"].PaymentMeans do
          xml["cbc"].PaymentMeansCode format_code(payment.payment_means_code, "BR-CL-16", "BT-81")
          xml["cbc"].PaymentDueDate format_date(due_date) if @credit_note && due_date
          xml["cbc"].PaymentID payment.payment_id if payment.payment_id
          if payment.card_account_id
            xml["cac"].CardAccount do
              xml["cbc"].PrimaryAccountNumberID payment.card_account_id
              xml["cbc"].NetworkID(payment.card_network_id || "mapped-from-cii")
              xml["cbc"].HolderName payment.card_holder_name if payment.card_holder_name
            end
          end
          if payment.account_id
            xml["cac"].PayeeFinancialAccount do
              xml["cbc"].ID payment.account_id
              xml["cbc"].Name payment.account_name if payment.account_name
              if payment.payment_service_provider_id
                xml["cac"].FinancialInstitutionBranch do
                  xml["cbc"].ID payment.payment_service_provider_id
                end
              end
            end
          end
          if payment.mandate_reference || payment.debited_account_id
            xml["cac"].PaymentMandate do
              xml["cbc"].ID payment.mandate_reference if payment.mandate_reference
              if payment.debited_account_id
                xml["cac"].PayerFinancialAccount do
                  xml["cbc"].ID payment.debited_account_id
                end
              end
            end
          end
        end
      end

      def build_payment_terms(xml, payment_terms)
        xml["cac"].PaymentTerms do
          xml["cbc"].Note payment_terms
        end
      end

      # The amounts in the currency the model states, else in the invoice
      # currency (BT-5)
      def build_tax_total(xml, breakdown, currency_code)
        xml["cac"].TaxTotal do
          xml["cbc"].TaxAmount(format_amount(breakdown.tax_amount, "BT-110"),
                               currencyID: format_currency(breakdown.currency_code, currency_code, "BT-110"))
          breakdown.subtotals.each do |sub|
            xml["cac"].TaxSubtotal do
              xml["cbc"].TaxableAmount(format_amount(sub.taxable_amount, "BT-116"),
                                       currencyID: format_currency(sub.currency_code, currency_code, "BT-116"))
              xml["cbc"].TaxAmount(format_amount(sub.tax_amount, "BT-117"),
                                   currencyID: sub.currency_code || currency_code)
              xml["cac"].TaxCategory do
                xml["cbc"].ID format_code(sub.category_code, "BR-CL-17", "BT-118")
                xml["cbc"].Percent format_decimal(sub.percent) if sub.percent
                xml["cbc"].TaxExemptionReasonCode format_code(sub.exemption_reason_code, "BR-CL-22", "BT-121") if sub.exemption_reason_code
                xml["cbc"].TaxExemptionReason sub.exemption_reason if sub.exemption_reason
                xml["cac"].TaxScheme do
                  xml["cbc"].ID "VAT"
                end
              end
            end
          end
        end
      end

      # BT-111, a second cac:TaxTotal without breakdown
      def build_tax_currency_total(xml, doc)
        xml["cac"].TaxTotal do
          xml["cbc"].TaxAmount(format_amount(doc.tax_breakdown.tax_amount_in_tax_currency, "BT-111"),
                               currencyID: doc.tax_currency_code)
        end
      end

      def build_monetary_total(xml, totals, currency_code)
        xml["cac"].LegalMonetaryTotal do
          xml["cbc"].LineExtensionAmount(format_amount(totals.line_extension_amount, "BT-106"),
                                         currencyID: currency_code)
          xml["cbc"].TaxExclusiveAmount(format_amount(totals.tax_exclusive_amount, "BT-109"),
                                        currencyID: currency_code)
          xml["cbc"].TaxInclusiveAmount(format_amount(totals.tax_inclusive_amount, "BT-112"),
                                        currencyID: currency_code)
          if totals.allowance_total_amount
            xml["cbc"].AllowanceTotalAmount(format_amount(totals.allowance_total_amount, "BT-107"),
                                            currencyID: currency_code)
          end
          if totals.charge_total_amount
            xml["cbc"].ChargeTotalAmount(format_amount(totals.charge_total_amount, "BT-108"),
                                          currencyID: currency_code)
          end
          if totals.prepaid_amount
            xml["cbc"].PrepaidAmount(format_amount(totals.prepaid_amount, "BT-113"),
                                     currencyID: currency_code)
          end
          if totals.payable_rounding_amount
            xml["cbc"].PayableRoundingAmount(format_amount(totals.payable_rounding_amount, "BT-114"),
                                              currencyID: currency_code)
          end
          xml["cbc"].PayableAmount(format_amount(totals.payable_amount, "BT-115"),
                                   currencyID: currency_code)
        end
      end

      # The amounts in the currency the model states, else in the invoice
      # currency (BT-5)
      def build_allowance_charge(xml, ac, currency_code)
        currency_code = format_currency(ac.currency_code, currency_code, allowance_charge_term(ac, :amount))
        xml["cac"].AllowanceCharge do
          xml["cbc"].ChargeIndicator ac.charge_indicator.to_s
          xml["cbc"].AllowanceChargeReasonCode format_code(ac.reason_code, ac.charge? ? "BR-CL-20" : "BR-CL-19", allowance_charge_term(ac, :reason_code)) if ac.reason_code
          xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
          xml["cbc"].MultiplierFactorNumeric format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["cbc"].Amount(format_amount(ac.amount, allowance_charge_term(ac, :amount)), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_amount(ac.base_amount, allowance_charge_term(ac, :base_amount)), currencyID: currency_code) if ac.base_amount
          if ac.tax_category_code
            xml["cac"].TaxCategory do
              xml["cbc"].ID format_code(ac.tax_category_code, "BR-CL-17", allowance_charge_term(ac, :tax_category_code))
              xml["cbc"].Percent format_decimal(ac.tax_percent) if ac.tax_percent
              xml["cac"].TaxScheme do
                xml["cbc"].ID "VAT"
              end
            end
          end
        end
      end

      def build_line(xml, line, currency_code)
        line_method = @credit_note ? :CreditNoteLine : :InvoiceLine
        quantity_method = @credit_note ? :CreditedQuantity : :InvoicedQuantity

        xml["cac"].send(line_method) do
          xml["cbc"].ID line.id
          xml["cbc"].Note line.note if line.note
          xml["cbc"].send(quantity_method, format_decimal(line.invoiced_quantity),
                          unitCode: format_code(line.unit_code, "BR-CL-23", "BT-130"))
          xml["cbc"].LineExtensionAmount(format_amount(line.line_extension_amount, "BT-131"),
                                         currencyID: currency_code)
          build_line_period(xml, line) if line.period_start_date || line.period_end_date
          build_line_object_identifier(xml, line) if line.object_identifier
          line.allowance_charges.each { |ac| build_line_allowance_charge(xml, ac, currency_code) }
          build_item(xml, line.item) if line.item
          build_price(xml, line.price, currency_code) if line.price
        end
      end

      def build_line_period(xml, line)
        xml["cac"].InvoicePeriod do
          xml["cbc"].StartDate format_date(line.period_start_date) if line.period_start_date
          xml["cbc"].EndDate format_date(line.period_end_date) if line.period_end_date
        end
      end

      def build_line_object_identifier(xml, line)
        attrs = {}
        attrs[:schemeID] = format_code(line.object_identifier_scheme, "BR-CL-07", "BT-128-1") if line.object_identifier_scheme
        xml["cac"].DocumentReference do
          xml["cbc"].ID(line.object_identifier, attrs)
          xml["cbc"].DocumentTypeCode LINE_OBJECT_IDENTIFIER_TYPE_CODE
        end
      end

      # Like {#build_allowance_charge}, without the VAT category, which the
      # line has at its item
      def build_line_allowance_charge(xml, ac, currency_code)
        xml["cac"].AllowanceCharge do
          xml["cbc"].ChargeIndicator ac.charge_indicator.to_s
          xml["cbc"].AllowanceChargeReasonCode format_code(ac.reason_code, ac.charge? ? "BR-CL-20" : "BR-CL-19", allowance_charge_term(ac, :reason_code)) if ac.reason_code
          xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
          xml["cbc"].MultiplierFactorNumeric format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["cbc"].Amount(format_amount(ac.amount, allowance_charge_term(ac, :amount)), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_amount(ac.base_amount, allowance_charge_term(ac, :base_amount)), currencyID: currency_code) if ac.base_amount
        end
      end

      def build_item(xml, item)
        xml["cac"].Item do
          xml["cbc"].Description item.description if item.description
          xml["cbc"].Name item.name
          if item.sellers_identifier
            xml["cac"].SellersItemIdentification do
              xml["cbc"].ID item.sellers_identifier
            end
          end
          if item.tax_category
            xml["cac"].ClassifiedTaxCategory do
              xml["cbc"].ID format_code(item.tax_category, "BR-CL-18", "BT-151")
              xml["cbc"].Percent format_decimal(item.tax_percent) if item.tax_percent
              xml["cac"].TaxScheme do
                xml["cbc"].ID "VAT"
              end
            end
          end
        end
      end

      def build_price(xml, price, currency_code)
        xml["cac"].Price do
          xml["cbc"].PriceAmount(format_decimal(price.amount), currencyID: currency_code)
          if price.base_quantity
            attrs = {}
            attrs[:unitCode] = format_code(price.base_quantity_unit_code, "BR-CL-23", "BT-150") if price.base_quantity_unit_code
            xml["cbc"].BaseQuantity(format_decimal(price.base_quantity), attrs)
          end
        end
      end
    end
  end
end
