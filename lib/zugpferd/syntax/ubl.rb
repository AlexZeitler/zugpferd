require "nokogiri"
require_relative "../document"
require_relative "../ubl/mapping"
require_relative "../value_formatter"
require_relative "../payment_account_check"
require_relative "ubl_limits"
require_relative "../sanitizing_document"
require_relative "../model/document_types"

module Zugpferd
  module Syntax
    module UBL
      # Writes a {Document} as UBL 2.1 Invoice or Credit Note XML.
      #
      # It knows the syntax and nothing else: where each business term goes,
      # in which order, with which attributes, see {Zugpferd::UBL::Mapping}.
      # It checks no value, rounds no amount and refuses no code: what it is
      # given has been decided by {Builder} or a converter. A value that is nil
      # is left out. It refuses only what UBL has no place for, with
      # {UnwritableValueError}.
      #
      # @example
      #   xml = Zugpferd::Syntax::UBL::Serializer.new.serialize(document)
      class Serializer
        include Zugpferd::UBL::Mapping

        # A document whose type code (BT-3) denotes a credit note becomes a
        # <CreditNote>, see {Model::DocumentTypes::CREDIT_NOTE_CODES}; all
        # others an <Invoice>.
        #
        # @param document [Document]
        # @return [String] UTF-8 encoded XML string
        # @raise [Zugpferd::UnwritableValueError] if a credit note has a due date (BT-9) but
        #   no payment instructions (BG-16), if the payment account name (BT-85) or the
        #   payment service provider identifier (BT-86) comes without the account (BT-84), if
        #   the payment card holder name (BT-88) comes without the card number (BT-87), or if
        #   a seller identifier (BT-29) or the payee identifier (BT-60) has the scheme SEPA
        def serialize(document)
          Limits.new.check(document)
          @credit_note = Model::DocumentTypes.credit_note?(document.type_code)

          builder = Nokogiri::XML::Builder.new({encoding: "UTF-8"}, SanitizingDocument.new) do |xml|
            if @credit_note
              xml.CreditNote(:xmlns => CN_NS["cn"],
                "xmlns:cac" => CN_NS["cac"],
                "xmlns:cbc" => CN_NS["cbc"]) do
                build_document(xml, document)
              end
            else
              xml.Invoice(:xmlns => NS["ubl"],
                "xmlns:cac" => NS["cac"],
                "xmlns:cbc" => NS["cbc"]) do
                build_document(xml, document)
              end
            end
          end
          builder.to_xml
        end

        private

        # A decimal as the syntax writes it, see {ValueFormatter.format_decimal}
        def decimal(value)
          ValueFormatter.format_decimal(value)
        end

        def build_document(xml, doc)
          xml["cbc"].CustomizationID doc.customization_id if doc.customization_id
          xml["cbc"].ProfileID doc.profile_id if doc.profile_id
          xml["cbc"].ID doc.number if doc.number
          xml["cbc"].IssueDate format_date(doc.issue_date) if doc.issue_date
          # The XSD puts the VAT point date (BT-7) after the notes in an
          # Invoice, before the type code in a CreditNote
          if @credit_note
            build_tax_point_date(xml, doc)
            xml["cbc"].CreditNoteTypeCode doc.type_code if doc.type_code
            build_notes(xml, doc.notes)
          else
            xml["cbc"].DueDate format_date(doc.due_date) if doc.due_date
            xml["cbc"].InvoiceTypeCode doc.type_code if doc.type_code
            build_notes(xml, doc.notes)
            build_tax_point_date(xml, doc)
          end
          xml["cbc"].DocumentCurrencyCode doc.currency_code if doc.currency_code
          xml["cbc"].TaxCurrencyCode doc.tax_currency_code if doc.tax_currency_code
          xml["cbc"].AccountingCost doc.buyer_accounting_reference if doc.buyer_accounting_reference
          xml["cbc"].BuyerReference doc.buyer_reference if doc.buyer_reference
          build_invoice_period(xml, doc.delivery&.invoicing_period, doc.tax_point_date_code)
          build_order_reference(xml, doc) if doc.purchase_order_reference || doc.seller_order_reference
          doc.preceding_invoices.each { |pi| build_preceding_invoice(xml, pi) }
          build_document_reference(xml, "DespatchDocumentReference", doc.despatch_advice_reference)
          build_document_reference(xml, "ReceiptDocumentReference", doc.receiving_advice_reference)
          # In an Invoice the tender or lot reference (BT-17) comes before the
          # contract reference, in a CreditNote after the additional documents
          build_document_reference(xml, "OriginatorDocumentReference", doc.tender_or_lot_reference) unless @credit_note
          build_document_reference(xml, "ContractDocumentReference", doc.contract_reference)

          doc.additional_documents.each { |ad| build_additional_document(xml, ad) }
          build_invoiced_object_identifier(xml, doc.invoiced_object_identifier) if doc.invoiced_object_identifier

          build_project_reference(xml, doc.project_reference) if doc.project_reference
          build_document_reference(xml, "OriginatorDocumentReference", doc.tender_or_lot_reference) if @credit_note

          # The creditor identifier (BT-90) belongs to the party that collects
          # the direct debit: the payee if there is one, as under factoring
          creditor_reference_id = doc.payment_instructions&.direct_debit&.creditor_reference_id
          build_supplier(xml, doc.seller, (creditor_reference_id unless doc.payee)) if doc.seller
          build_customer(xml, doc.buyer) if doc.buyer
          build_payee(xml, doc.payee, creditor_reference_id) if doc.payee
          build_tax_representative(xml, doc.seller_tax_representative) if doc.seller_tax_representative
          build_delivery(xml, doc.delivery) if doc.delivery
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

        # BT-21 as "#AAI#" before the note, see NOTE_SUBJECT_CODE
        def build_notes(xml, notes)
          notes.each do |note|
            subject_code = note.subject_code
            xml["cbc"].Note(subject_code ? "##{subject_code}##{note.content}" : note.content)
          end
        end

        def build_tax_point_date(xml, doc)
          xml["cbc"].TaxPointDate format_date(doc.tax_point_date) if doc.tax_point_date
        end

        def build_document_reference(xml, element_name, id)
          return unless id

          xml["cac"].send(element_name) do
            xml["cbc"].ID id
          end
        end

        def build_invoiced_object_identifier(xml, identifier)
          xml["cac"].AdditionalDocumentReference do
            build_identifier(xml, "ID", identifier)
            xml["cbc"].DocumentTypeCode INVOICED_OBJECT_IDENTIFIER_TYPE_CODE
          end
        end

        def build_supplier(xml, seller, creditor_reference_id)
          xml["cac"].AccountingSupplierParty do
            build_party(xml, seller, seller.identifiers, creditor_reference_id: creditor_reference_id, seller: true)
          end
        end

        def build_customer(xml, buyer)
          xml["cac"].AccountingCustomerParty do
            build_party(xml, buyer, [buyer.identifier].compact)
          end
        end

        # BG-10, with the creditor identifier (BT-90) if the payee collects
        # the direct debit
        def build_payee(xml, payee, creditor_reference_id)
          xml["cac"].PayeeParty do
            if payee.identifier
              xml["cac"].PartyIdentification do
                build_identifier(xml, "ID", payee.identifier)
              end
            end
            build_creditor_reference(xml, creditor_reference_id) if creditor_reference_id
            build_party_name(xml, payee.name)
            if payee.legal_registration_id
              xml["cac"].PartyLegalEntity do
                build_identifier(xml, "CompanyID", payee.legal_registration_id)
              end
            end
          end
        end

        # BG-11. The UBL syntax rules allow nothing else in it (UBL-CR-296 to UBL-CR-341)
        def build_tax_representative(xml, representative)
          xml["cac"].TaxRepresentativeParty do
            build_party_name(xml, representative.name)
            build_postal_address(xml, representative.postal_address, "BT-69") if representative.postal_address
            if representative.vat_identifier
              xml["cac"].PartyTaxScheme do
                xml["cbc"].CompanyID representative.vat_identifier
                xml["cac"].TaxScheme do
                  xml["cbc"].ID "VAT"
                end
              end
            end
          end
        end

        def build_party_name(xml, name)
          return unless name

          xml["cac"].PartyName do
            xml["cbc"].Name name
          end
        end

        def build_creditor_reference(xml, creditor_reference_id)
          xml["cac"].PartyIdentification do
            xml["cbc"].ID(creditor_reference_id, schemeID: CREDITOR_REFERENCE_SCHEME)
          end
        end

        # Seller-only terms are written only for the seller
        def build_party(xml, party, identifiers, creditor_reference_id: nil, seller: false)
          xml["cac"].Party do
            build_identifier(xml, "EndpointID", party.electronic_address) if party.electronic_address

            identifiers.each do |identifier|
              xml["cac"].PartyIdentification do
                build_identifier(xml, "ID", identifier)
              end
            end

            build_creditor_reference(xml, creditor_reference_id) if creditor_reference_id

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
              xml["cbc"].RegistrationName party.name if party.name
              if party.legal_registration_id
                build_identifier(xml, "CompanyID", party.legal_registration_id)
              end
              xml["cbc"].CompanyLegalForm party.legal_form if seller && party.legal_form
            end

            build_contact(xml, party.contact) if party.contact
          end
        end

        def build_identifier(xml, element_name, identifier)
          attrs = {}
          attrs[:schemeID] = identifier.scheme if identifier.scheme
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
          return unless addr.country_code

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

        # The invoicing period (BG-14) and the VAT point date code (BT-8),
        # which UBL writes into cac:InvoicePeriod as well
        def build_invoice_period(xml, period, tax_point_date_code)
          return unless period || tax_point_date_code

          xml["cac"].InvoicePeriod do
            xml["cbc"].StartDate format_date(period.start_date) if period&.start_date
            xml["cbc"].EndDate format_date(period.end_date) if period&.end_date
            xml["cbc"].DescriptionCode tax_point_date_code if tax_point_date_code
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
            xml["cbc"].ID ad.id if ad.id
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
              xml["cbc"].ID preceding.number if preceding.number
              xml["cbc"].IssueDate format_date(preceding.issue_date) if preceding.issue_date
            end
          end
        end

        # BG-13 but the invoicing period (BG-14), which is cac:InvoicePeriod of
        # the document, see {#build_invoice_period}
        def build_delivery(xml, delivery)
          return unless delivery.actual_delivery_date || delivery.location_identifier ||
            delivery.deliver_to_address || delivery.party_name

          xml["cac"].Delivery do
            xml["cbc"].ActualDeliveryDate format_date(delivery.actual_delivery_date) if delivery.actual_delivery_date
            if delivery.location_identifier || delivery.deliver_to_address
              xml["cac"].DeliveryLocation do
                build_identifier(xml, "ID", delivery.location_identifier) if delivery.location_identifier
                if delivery.deliver_to_address
                  xml["cac"].Address do
                    build_address_fields(xml, delivery.deliver_to_address, "BT-80")
                  end
                end
              end
            end
            if delivery.party_name
              xml["cac"].DeliveryParty do
                xml["cac"].PartyName do
                  xml["cbc"].Name delivery.party_name
                end
              end
            end
          end
        end

        # One cac:PaymentMeans per credit transfer (BG-17), at least one, each
        # with the payment means code and the remittance information (BT-83),
        # see PAYMENT_MEANS. The first has what UBL allows once: the payment
        # means text (BT-82), the due date of a credit note, the card (BG-18)
        # and the mandate (BG-19)
        def build_payment_means(xml, payment, due_date = nil)
          credit_transfers = payment.credit_transfers.empty? ? [nil] : payment.credit_transfers
          credit_transfers.each_with_index do |credit_transfer, index|
            xml["cac"].PaymentMeans do
              build_payment_means_content(xml, payment, credit_transfer, (due_date if index.zero?), first: index.zero?)
            end
          end
        end

        # A credit note has no cbc:DueDate, BT-9 is written as PaymentDueDate instead.
        def build_payment_means_content(xml, payment, credit_transfer, due_date, first:)
          code = payment.payment_means_code
          # The payment means text (BT-82) is the name of the code
          attrs = {}
          attrs[:name] = payment.payment_means_text if first && payment.payment_means_text
          xml["cbc"].PaymentMeansCode(code, attrs) if code || attrs.any?
          xml["cbc"].PaymentDueDate format_date(due_date) if @credit_note && due_date
          xml["cbc"].PaymentID payment.payment_id if payment.payment_id
          build_card_account(xml, payment.payment_card) if first && payment.payment_card&.account_id
          build_credit_transfer(xml, credit_transfer) if credit_transfer&.account_id
          debit = payment.direct_debit
          build_payment_mandate(xml, debit) if first && (debit&.mandate_reference || debit&.debited_account_id)
        end

        def build_card_account(xml, card)
          xml["cac"].CardAccount do
            xml["cbc"].PrimaryAccountNumberID card.account_id
            xml["cbc"].NetworkID(card.network_id || "mapped-from-cii")
            xml["cbc"].HolderName card.holder_name if card.holder_name
          end
        end

        def build_credit_transfer(xml, credit_transfer)
          xml["cac"].PayeeFinancialAccount do
            xml["cbc"].ID credit_transfer.account_id
            xml["cbc"].Name credit_transfer.account_name if credit_transfer.account_name
            if credit_transfer.payment_service_provider_id
              xml["cac"].FinancialInstitutionBranch do
                xml["cbc"].ID credit_transfer.payment_service_provider_id
              end
            end
          end
        end

        # BG-19 but the creditor identifier (BT-90), which is written at the
        # payee or the seller
        def build_payment_mandate(xml, debit)
          xml["cac"].PaymentMandate do
            xml["cbc"].ID debit.mandate_reference if debit.mandate_reference
            if debit.debited_account_id
              xml["cac"].PayerFinancialAccount do
                xml["cbc"].ID debit.debited_account_id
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
          return if breakdown.tax_amount.nil? && breakdown.subtotals.empty?

          xml["cac"].TaxTotal do
            xml["cbc"].TaxAmount(decimal(breakdown.tax_amount), currencyID: breakdown.currency_code || currency_code) if breakdown.tax_amount
            breakdown.subtotals.each do |sub|
              xml["cac"].TaxSubtotal do
                xml["cbc"].TaxableAmount(decimal(sub.taxable_amount), currencyID: sub.currency_code || currency_code) if sub.taxable_amount
                xml["cbc"].TaxAmount(decimal(sub.tax_amount), currencyID: sub.currency_code || currency_code) if sub.tax_amount
                xml["cac"].TaxCategory do
                  xml["cbc"].ID sub.category_code if sub.category_code
                  xml["cbc"].Percent decimal(sub.percent) if sub.percent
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
            xml["cbc"].TaxAmount(decimal(doc.tax_breakdown.tax_amount_in_tax_currency),
              currencyID: doc.tax_currency_code)
          end
        end

        def build_monetary_total(xml, totals, currency_code)
          xml["cac"].LegalMonetaryTotal do
            xml["cbc"].LineExtensionAmount(decimal(totals.line_extension_amount), currencyID: currency_code) if totals.line_extension_amount
            xml["cbc"].TaxExclusiveAmount(decimal(totals.tax_exclusive_amount), currencyID: currency_code) if totals.tax_exclusive_amount
            xml["cbc"].TaxInclusiveAmount(decimal(totals.tax_inclusive_amount), currencyID: currency_code) if totals.tax_inclusive_amount
            xml["cbc"].AllowanceTotalAmount(decimal(totals.allowance_total_amount), currencyID: currency_code) if totals.allowance_total_amount
            xml["cbc"].ChargeTotalAmount(decimal(totals.charge_total_amount), currencyID: currency_code) if totals.charge_total_amount
            xml["cbc"].PrepaidAmount(decimal(totals.prepaid_amount), currencyID: currency_code) if totals.prepaid_amount
            xml["cbc"].PayableRoundingAmount(decimal(totals.payable_rounding_amount), currencyID: currency_code) if totals.payable_rounding_amount
            xml["cbc"].PayableAmount(decimal(totals.payable_amount), currencyID: currency_code) if totals.payable_amount
          end
        end

        # The amounts in the currency the model states, else in the invoice
        # currency (BT-5)
        def build_allowance_charge(xml, ac, currency_code)
          currency_code = ac.currency_code || currency_code
          xml["cac"].AllowanceCharge do
            xml["cbc"].ChargeIndicator ac.charge_indicator.to_s unless ac.charge_indicator.nil?
            xml["cbc"].AllowanceChargeReasonCode ac.reason_code if ac.reason_code
            xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
            xml["cbc"].MultiplierFactorNumeric decimal(ac.multiplier_factor) if ac.multiplier_factor
            xml["cbc"].Amount(decimal(ac.amount), currencyID: currency_code) if ac.amount
            xml["cbc"].BaseAmount(decimal(ac.base_amount), currencyID: currency_code) if ac.base_amount
            if ac.tax_category_code
              xml["cac"].TaxCategory do
                xml["cbc"].ID ac.tax_category_code
                xml["cbc"].Percent decimal(ac.tax_percent) if ac.tax_percent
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
            xml["cbc"].ID line.id if line.id
            xml["cbc"].Note line.note if line.note
            if line.invoiced_quantity
              xml["cbc"].send(quantity_method, decimal(line.invoiced_quantity), {unitCode: line.unit_code}.compact)
            end
            xml["cbc"].LineExtensionAmount(decimal(line.line_extension_amount), currencyID: currency_code) if line.line_extension_amount
            xml["cbc"].AccountingCost line.buyer_accounting_reference if line.buyer_accounting_reference
            build_line_period(xml, line) if line.period_start_date || line.period_end_date
            if line.purchase_order_line_reference
              xml["cac"].OrderLineReference do
                xml["cbc"].LineID line.purchase_order_line_reference
              end
            end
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
            xml["cbc"].ChargeIndicator ac.charge_indicator.to_s unless ac.charge_indicator.nil?
            xml["cbc"].AllowanceChargeReasonCode ac.reason_code if ac.reason_code
            xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
            xml["cbc"].MultiplierFactorNumeric decimal(ac.multiplier_factor) if ac.multiplier_factor
            xml["cbc"].Amount(decimal(ac.amount), currencyID: currency_code) if ac.amount
            xml["cbc"].BaseAmount(decimal(ac.base_amount), currencyID: currency_code) if ac.base_amount
          end
        end

        def build_item(xml, item)
          xml["cac"].Item do
            xml["cbc"].Description item.description if item.description
            xml["cbc"].Name item.name if item.name
            if item.buyers_identifier
              xml["cac"].BuyersItemIdentification do
                xml["cbc"].ID item.buyers_identifier
              end
            end
            if item.sellers_identifier
              xml["cac"].SellersItemIdentification do
                xml["cbc"].ID item.sellers_identifier
              end
            end
            if item.standard_identifier
              xml["cac"].StandardItemIdentification do
                build_identifier(xml, "ID", item.standard_identifier)
              end
            end
            if item.origin_country_code
              xml["cac"].OriginCountry do
                xml["cbc"].IdentificationCode item.origin_country_code
              end
            end
            item.classifications.each { |classification| build_classification(xml, classification) }
            if item.tax_category
              xml["cac"].ClassifiedTaxCategory do
                xml["cbc"].ID item.tax_category
                xml["cbc"].Percent decimal(item.tax_percent) if item.tax_percent
                xml["cac"].TaxScheme do
                  xml["cbc"].ID "VAT"
                end
              end
            end
            item.item_attributes.each do |attribute|
              xml["cac"].AdditionalItemProperty do
                xml["cbc"].Name attribute.name if attribute.name
                xml["cbc"].Value attribute.value if attribute.value
              end
            end
          end
        end

        # BT-158 with its scheme (BT-158-1) and scheme version (BT-158-2)
        def build_classification(xml, classification)
          attrs = {}
          attrs[:listID] = classification.scheme if classification.scheme
          attrs[:listVersionID] = classification.scheme_version if classification.scheme_version
          xml["cac"].CommodityClassification do
            xml["cbc"].ItemClassificationCode(classification.value, attrs)
          end
        end

        def build_price(xml, price, currency_code)
          xml["cac"].Price do
            xml["cbc"].PriceAmount(decimal(price.amount), currencyID: currency_code) if price.amount
            if price.base_quantity
              attrs = {}
              attrs[:unitCode] = price.base_quantity_unit_code if price.base_quantity_unit_code
              xml["cbc"].BaseQuantity(decimal(price.base_quantity), attrs)
            end
            build_price_discount(xml, price, currency_code) if price.discount_amount || price.gross_amount
          end
        end

        # The item price discount (BT-147) and the gross price (BT-148), as an
        # allowance of the price. cbc:Amount is mandatory there, so a gross
        # price without a discount has one of 0. Prices, not amounts: no
        # business rule limits their decimals
        def build_price_discount(xml, price, currency_code)
          xml["cac"].AllowanceCharge do
            xml["cbc"].ChargeIndicator "false"
            xml["cbc"].Amount(decimal(price.discount_amount || 0), currencyID: currency_code)
            xml["cbc"].BaseAmount(decimal(price.gross_amount), currencyID: currency_code) if price.gross_amount
          end
        end
      end
    end
  end
end
