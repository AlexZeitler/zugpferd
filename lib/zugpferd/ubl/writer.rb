require "nokogiri"
require_relative "mapping"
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

      # Serializes a billing document to UBL 2.1 XML. A document whose type
      # code (BT-3) denotes a credit note becomes a <CreditNote>, see
      # {Model::DocumentTypes::CREDIT_NOTE_CODES}; all others an <Invoice>.
      #
      # @param document [Model::BillingDocument] the document to serialize
      # @return [String] UTF-8 encoded XML string
      # @raise [Zugpferd::UnwritableValueError] if a credit note has a due date (BT-9) but
      #   no payment instructions (BG-16), or if the payment account name (BT-85) or the
      #   payment service provider identifier (BT-86) comes without the account (BT-84)
      def write(document)
        @credit_note = Model::DocumentTypes.credit_note?(document.type_code)
        check_due_date(document)
        check_payment_account(document.payment_instructions, "UBL")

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

      def build_document(xml, doc)
        xml["cbc"].CustomizationID doc.customization_id if doc.customization_id
        xml["cbc"].ProfileID doc.profile_id if doc.profile_id
        xml["cbc"].ID doc.number
        xml["cbc"].IssueDate format_date(doc.issue_date)
        xml["cbc"].DueDate format_date(doc.due_date) if doc.due_date && !@credit_note
        if @credit_note
          xml["cbc"].CreditNoteTypeCode doc.type_code
        else
          xml["cbc"].InvoiceTypeCode doc.type_code
        end
        xml["cbc"].Note doc.note if doc.note
        xml["cbc"].DocumentCurrencyCode doc.currency_code
        xml["cbc"].TaxCurrencyCode doc.tax_currency_code if doc.tax_currency_code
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
        build_payment_terms(xml, doc.payment_instructions) if doc.payment_instructions&.note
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

      def build_supplier(xml, party, payment_instructions = nil)
        xml["cac"].AccountingSupplierParty do
          build_party(xml, party,
            creditor_reference_id: payment_instructions&.creditor_reference_id, seller: true)
        end
      end

      def build_customer(xml, party)
        xml["cac"].AccountingCustomerParty do
          build_party(xml, party)
        end
      end

      # Seller-only terms are written only for the seller
      def build_party(xml, party, creditor_reference_id: nil, seller: false)
        xml["cac"].Party do
          if party.electronic_address
            attrs = {}
            attrs[:schemeID] = party.electronic_address_scheme if party.electronic_address_scheme
            xml["cbc"].EndpointID(party.electronic_address, attrs)
          end

          if party.identifier
            xml["cac"].PartyIdentification do
              xml["cbc"].ID party.identifier
            end
          end

          if creditor_reference_id
            xml["cac"].PartyIdentification do
              xml["cbc"].ID(creditor_reference_id, schemeID: "SEPA")
            end
          end

          if party.trading_name
            xml["cac"].PartyName do
              xml["cbc"].Name party.trading_name
            end
          end

          build_postal_address(xml, party.postal_address) if party.postal_address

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

      def build_postal_address(xml, addr)
        xml["cac"].PostalAddress do
          build_address_fields(xml, addr)
        end
      end

      def build_address_fields(xml, addr)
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
          xml["cbc"].IdentificationCode addr.country_code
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
                attrs[:mimeCode] = ad.mime_code if ad.mime_code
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
                build_address_fields(xml, doc.deliver_to_address)
              end
            end
          end
        end
      end

      # A credit note has no cbc:DueDate, BT-9 is written as PaymentDueDate instead.
      def build_payment_means(xml, payment, due_date = nil)
        xml["cac"].PaymentMeans do
          xml["cbc"].PaymentMeansCode payment.payment_means_code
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
          if payment.mandate_reference
            xml["cac"].PaymentMandate do
              xml["cbc"].ID payment.mandate_reference
              if payment.debited_account_id
                xml["cac"].PayerFinancialAccount do
                  xml["cbc"].ID payment.debited_account_id
                end
              end
            end
          end
        end
      end

      def build_payment_terms(xml, payment)
        xml["cac"].PaymentTerms do
          xml["cbc"].Note payment.note
        end
      end

      # The amounts in the currency the model states, else in the invoice
      # currency (BT-5)
      def build_tax_total(xml, breakdown, currency_code)
        xml["cac"].TaxTotal do
          xml["cbc"].TaxAmount(format_decimal(breakdown.tax_amount),
                               currencyID: breakdown.currency_code || currency_code)
          breakdown.subtotals.each do |sub|
            xml["cac"].TaxSubtotal do
              xml["cbc"].TaxableAmount(format_decimal(sub.taxable_amount),
                                       currencyID: sub.currency_code || currency_code)
              xml["cbc"].TaxAmount(format_decimal(sub.tax_amount),
                                   currencyID: sub.currency_code || currency_code)
              xml["cac"].TaxCategory do
                xml["cbc"].ID sub.category_code
                xml["cbc"].Percent format_decimal(sub.percent) if sub.percent
                xml["cbc"].TaxExemptionReasonCode sub.exemption_reason_code if sub.exemption_reason_code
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
          xml["cbc"].TaxAmount(format_decimal(doc.tax_breakdown.tax_amount_in_tax_currency),
                               currencyID: doc.tax_currency_code)
        end
      end

      def build_monetary_total(xml, totals, currency_code)
        xml["cac"].LegalMonetaryTotal do
          xml["cbc"].LineExtensionAmount(format_decimal(totals.line_extension_amount),
                                         currencyID: currency_code)
          xml["cbc"].TaxExclusiveAmount(format_decimal(totals.tax_exclusive_amount),
                                        currencyID: currency_code)
          xml["cbc"].TaxInclusiveAmount(format_decimal(totals.tax_inclusive_amount),
                                        currencyID: currency_code)
          if totals.allowance_total_amount
            xml["cbc"].AllowanceTotalAmount(format_decimal(totals.allowance_total_amount),
                                            currencyID: currency_code)
          end
          if totals.charge_total_amount
            xml["cbc"].ChargeTotalAmount(format_decimal(totals.charge_total_amount),
                                          currencyID: currency_code)
          end
          if totals.prepaid_amount
            xml["cbc"].PrepaidAmount(format_decimal(totals.prepaid_amount),
                                     currencyID: currency_code)
          end
          if totals.payable_rounding_amount
            xml["cbc"].PayableRoundingAmount(format_decimal(totals.payable_rounding_amount),
                                              currencyID: currency_code)
          end
          xml["cbc"].PayableAmount(format_decimal(totals.payable_amount),
                                   currencyID: currency_code)
        end
      end

      # The amounts in the currency the model states, else in the invoice
      # currency (BT-5)
      def build_allowance_charge(xml, ac, currency_code)
        currency_code = ac.currency_code || currency_code
        xml["cac"].AllowanceCharge do
          xml["cbc"].ChargeIndicator ac.charge_indicator.to_s
          xml["cbc"].AllowanceChargeReasonCode ac.reason_code if ac.reason_code
          xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
          xml["cbc"].MultiplierFactorNumeric format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["cbc"].Amount(format_decimal(ac.amount), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_decimal(ac.base_amount), currencyID: currency_code) if ac.base_amount
          if ac.tax_category_code
            xml["cac"].TaxCategory do
              xml["cbc"].ID ac.tax_category_code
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
                          unitCode: line.unit_code)
          xml["cbc"].LineExtensionAmount(format_decimal(line.line_extension_amount),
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
        attrs[:schemeID] = line.object_identifier_scheme if line.object_identifier_scheme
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
          xml["cbc"].AllowanceChargeReasonCode ac.reason_code if ac.reason_code
          xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
          xml["cbc"].MultiplierFactorNumeric format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["cbc"].Amount(format_decimal(ac.amount), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_decimal(ac.base_amount), currencyID: currency_code) if ac.base_amount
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
              xml["cbc"].ID item.tax_category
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
            attrs[:unitCode] = price.base_quantity_unit_code if price.base_quantity_unit_code
            xml["cbc"].BaseQuantity(format_decimal(price.base_quantity), attrs)
          end
        end
      end
    end
  end
end
