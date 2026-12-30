require "nokogiri"
require_relative "../document"
require_relative "../cii/mapping"
require_relative "../value_formatter"
require_relative "../payment_account_check"
require_relative "cii_limits"
require_relative "../sanitizing_document"

module Zugpferd
  module Syntax
    module CII
      # Writes a {Document} as UN/CEFACT CII CrossIndustryInvoice XML.
      #
      # It knows the syntax and nothing else: where each business term goes,
      # in which order, with which attributes, see {Zugpferd::CII::Mapping}.
      # It checks no value, rounds no amount and refuses no code: what it is
      # given has been decided by {Builder} or a converter. It refuses only
      # what CII has no place for, with {UnwritableValueError}.
      #
      # @example
      #   xml = Zugpferd::Syntax::CII::Serializer.new.serialize(document)
      class Serializer
        include Zugpferd::CII::Mapping

        # Country code, check digits and up to 30 letters and digits, e.g. in groups of four.
        # The check digits are not verified: an IBAN with a typo is still meant as one, and
        # validators report it.
        IBAN = /\A[A-Z]{2}\d{2}[A-Z0-9]{11,30}\z/i
        private_constant :IBAN

        # @param document [Document]
        # @return [String] UTF-8 encoded XML string
        # @raise [Zugpferd::UnwritableValueError] if there is more than one preceding invoice
        #   (BG-3), if the payment account name (BT-85) or the payment service provider
        #   identifier (BT-86) comes without the account (BT-84), if the payment card holder
        #   name (BT-88) comes without the card number (BT-87), if a VAT breakdown
        #   entry (BG-23) or a document level allowance or charge (BG-20/BG-21) is in
        #   another currency than the invoice (BT-5), if the VAT point date (BT-7) or
        #   its code (BT-8) comes without a VAT breakdown entry, or if an item price
        #   discount (BT-147) comes without the gross price (BT-148)
        def serialize(document)
          Limits.new.check(document)

          builder = Nokogiri::XML::Builder.new({encoding: "UTF-8"}, SanitizingDocument.new) do |xml|
            xml["rsm"].CrossIndustryInvoice(
              "xmlns:rsm" => NS["rsm"],
              "xmlns:ram" => NS["ram"],
              "xmlns:qdt" => NS["qdt"],
              "xmlns:udt" => NS["udt"]
            ) do
              build_document_context(xml, document)
              build_exchanged_document(xml, document)
              build_transaction(xml, document)
            end
          end
          builder.to_xml
        end

        private

        # A decimal as the syntax writes it, see {ValueFormatter.format_decimal}
        def decimal(value)
          ValueFormatter.format_decimal(value)
        end

        def build_document_context(xml, doc)
          xml["rsm"].ExchangedDocumentContext do
            if doc.profile_id
              xml["ram"].BusinessProcessSpecifiedDocumentContextParameter do
                xml["ram"].ID doc.profile_id
              end
            end
            if doc.customization_id
              xml["ram"].GuidelineSpecifiedDocumentContextParameter do
                xml["ram"].ID doc.customization_id
              end
            end
          end
        end

        def build_exchanged_document(xml, doc)
          xml["rsm"].ExchangedDocument do
            xml["ram"].ID doc.number if doc.number
            xml["ram"].TypeCode doc.type_code if doc.type_code
            xml["ram"].IssueDateTime { date_time_string(xml, doc.issue_date) } if doc.issue_date
            doc.notes.each do |note|
              xml["ram"].IncludedNote do
                xml["ram"].Content note.content if note.content
                xml["ram"].SubjectCode note.subject_code if note.subject_code
              end
            end
          end
        end

        def build_transaction(xml, doc)
          xml["rsm"].SupplyChainTradeTransaction do
            doc.line_items.each { |li| build_line_item(xml, li) }
            build_agreement(xml, doc)
            build_delivery(xml, doc)
            build_settlement(xml, doc)
          end
        end

        def build_agreement(xml, doc)
          xml["ram"].ApplicableHeaderTradeAgreement do
            xml["ram"].BuyerReference doc.buyer_reference if doc.buyer_reference
            build_party(xml, "SellerTradeParty", doc.seller, doc.seller.identifiers, seller: true) if doc.seller
            build_party(xml, "BuyerTradeParty", doc.buyer, [doc.buyer.identifier].compact) if doc.buyer
            build_tax_representative(xml, doc.seller_tax_representative) if doc.seller_tax_representative

            if doc.seller_order_reference
              xml["ram"].SellerOrderReferencedDocument do
                xml["ram"].IssuerAssignedID doc.seller_order_reference
              end
            end

            build_buyer_order_reference(xml, doc) if doc.purchase_order_reference

            if doc.contract_reference
              xml["ram"].ContractReferencedDocument do
                xml["ram"].IssuerAssignedID doc.contract_reference
              end
            end

            doc.additional_documents.each { |ad| build_additional_document(xml, ad) }

            if doc.tender_or_lot_reference
              xml["ram"].AdditionalReferencedDocument do
                xml["ram"].IssuerAssignedID doc.tender_or_lot_reference
                xml["ram"].TypeCode TENDER_OR_LOT_REFERENCE_TYPE_CODE
              end
            end

            build_object_identifier(xml, doc.invoiced_object_identifier) if doc.invoiced_object_identifier

            if doc.project_reference
              xml["ram"].SpecifiedProcuringProject do
                xml["ram"].ID doc.project_reference
                xml["ram"].Name PROJECT_NAME
              end
            end
          end
        end

        def build_additional_document(xml, ad)
          xml["ram"].AdditionalReferencedDocument do
            xml["ram"].IssuerAssignedID ad.id if ad.id
            xml["ram"].URIID ad.external_uri if ad.external_uri
            xml["ram"].TypeCode ADDITIONAL_DOCUMENT_TYPE_CODE
            xml["ram"].Name ad.description if ad.description
            if ad.content
              attrs = {}
              attrs[:mimeCode] = ad.mime_code if ad.mime_code
              attrs[:filename] = ad.filename if ad.filename
              xml["ram"].AttachmentBinaryObject([ad.content].pack("m0"), attrs)
            end
          end
        end

        def build_buyer_order_reference(xml, doc)
          xml["ram"].BuyerOrderReferencedDocument do
            xml["ram"].IssuerAssignedID doc.purchase_order_reference
          end
        end

        # BG-11. The CII syntax rules allow nothing else in it (CII-SR-282 to CII-SR-291)
        def build_tax_representative(xml, representative)
          xml["ram"].SellerTaxRepresentativeTradeParty do
            xml["ram"].Name representative.name if representative.name
            build_postal_address(xml, representative.postal_address, "BT-69") if representative.postal_address
            if representative.vat_identifier
              xml["ram"].SpecifiedTaxRegistration do
                xml["ram"].ID(representative.vat_identifier, schemeID: "VA")
              end
            end
          end
        end

        # BG-10. CII-SR-451 allows one identifier, ram:ID or ram:GlobalID
        def build_payee(xml, payee)
          xml["ram"].PayeeTradeParty do
            build_party_identifier(xml, payee.identifier) if payee.identifier
            xml["ram"].Name payee.name if payee.name
            if payee.legal_registration_id
              xml["ram"].SpecifiedLegalOrganization do
                build_legal_registration_id(xml, payee.legal_registration_id)
              end
            end
          end
        end

        # The legal registration identifier of seller (BT-30), buyer (BT-47) or
        # payee (BT-61), with its scheme (BR-CL-11)
        def build_legal_registration_id(xml, identifier)
          attrs = {}
          attrs[:schemeID] = identifier.scheme if identifier.scheme
          xml["ram"].ID(identifier.value, attrs)
        end

        # ram:GlobalID with the scheme, ram:ID without, as for the seller
        # identifiers (BT-29)
        def build_party_identifier(xml, identifier)
          if identifier.scheme
            xml["ram"].GlobalID(identifier.value, schemeID: identifier.scheme)
          else
            xml["ram"].ID identifier.value
          end
        end

        # Seller-only terms are written only for the seller
        def build_party(xml, element_name, party, identifiers, seller: false)
          xml["ram"].send(element_name) do
            with_scheme, without_scheme = identifiers.partition(&:scheme)
            without_scheme.each { |identifier| xml["ram"].ID identifier.value }
            with_scheme.each do |identifier|
              xml["ram"].GlobalID(identifier.value,
                schemeID: identifier.scheme)
            end

            xml["ram"].Name party.name if party.name

            xml["ram"].Description party.legal_form if seller && party.legal_form

            if party.legal_registration_id || party.trading_name
              xml["ram"].SpecifiedLegalOrganization do
                if party.legal_registration_id
                  build_legal_registration_id(xml, party.legal_registration_id)
                end
                xml["ram"].TradingBusinessName party.trading_name if party.trading_name
              end
            end

            build_contact(xml, party.contact) if party.contact

            build_postal_address(xml, party.postal_address, seller ? "BT-40" : "BT-55") if party.postal_address

            if party.electronic_address
              xml["ram"].URIUniversalCommunication do
                attrs = {}
                attrs[:schemeID] = party.electronic_address.scheme if party.electronic_address.scheme
                xml["ram"].URIID(party.electronic_address.value, attrs)
              end
            end

            if party.vat_identifier
              xml["ram"].SpecifiedTaxRegistration do
                xml["ram"].ID(party.vat_identifier, schemeID: "VA")
              end
            end

            if seller && party.tax_registration_identifier
              xml["ram"].SpecifiedTaxRegistration do
                xml["ram"].ID(party.tax_registration_identifier, schemeID: "FC")
              end
            end
          end
        end

        def build_postal_address(xml, addr, country_term)
          xml["ram"].PostalTradeAddress do
            # Order as in the XSD
            xml["ram"].PostcodeCode addr.postal_zone if addr.postal_zone
            xml["ram"].LineOne addr.street_name if addr.street_name
            xml["ram"].LineTwo addr.additional_street_name if addr.additional_street_name
            xml["ram"].LineThree addr.address_line_3 if addr.address_line_3
            xml["ram"].CityName addr.city_name if addr.city_name
            xml["ram"].CountryID addr.country_code if addr.country_code
            xml["ram"].CountrySubDivisionName addr.country_subdivision if addr.country_subdivision
          end
        end

        def build_contact(xml, contact)
          xml["ram"].DefinedTradeContact do
            xml["ram"].PersonName contact.name if contact.name
            if contact.telephone
              xml["ram"].TelephoneUniversalCommunication do
                xml["ram"].CompleteNumber contact.telephone
              end
            end
            if contact.email
              xml["ram"].EmailURIUniversalCommunication do
                xml["ram"].URIID contact.email
              end
            end
          end
        end

        # BG-13 but the invoicing period (BG-14), which CII has in the
        # settlement, and the advice references (BT-15, BT-16)
        def build_delivery(xml, doc)
          delivery = doc.delivery
          xml["ram"].ApplicableHeaderTradeDelivery do
            build_ship_to(xml, delivery) if delivery
            if delivery&.actual_delivery_date
              xml["ram"].ActualDeliverySupplyChainEvent do
                xml["ram"].OccurrenceDateTime { date_time_string(xml, delivery.actual_delivery_date) }
              end
            end
            build_referenced_document(xml, "DespatchAdviceReferencedDocument", doc.despatch_advice_reference)
            build_referenced_document(xml, "ReceivingAdviceReferencedDocument", doc.receiving_advice_reference)
          end
        end

        # The deliver to location identifier (BT-71) with its scheme as
        # ram:GlobalID (BR-CL-26), the party name (BT-70) and the address (BG-15)
        def build_ship_to(xml, delivery)
          return unless delivery.location_identifier || delivery.party_name || delivery.deliver_to_address

          xml["ram"].ShipToTradeParty do
            build_party_identifier(xml, delivery.location_identifier) if delivery.location_identifier
            xml["ram"].Name delivery.party_name if delivery.party_name
            build_postal_address(xml, delivery.deliver_to_address, "BT-80") if delivery.deliver_to_address
          end
        end

        def build_referenced_document(xml, element_name, id)
          return unless id

          xml["ram"].send(element_name) do
            xml["ram"].IssuerAssignedID id
          end
        end

        def build_settlement(xml, doc)
          xml["ram"].ApplicableHeaderTradeSettlement do
            debit = doc.payment_instructions&.direct_debit
            xml["ram"].CreditorReferenceID debit.creditor_reference_id if debit&.creditor_reference_id

            if doc.payment_instructions&.payment_id
              xml["ram"].PaymentReference doc.payment_instructions.payment_id
            end

            xml["ram"].TaxCurrencyCode doc.tax_currency_code if doc.tax_currency_code
            xml["ram"].InvoiceCurrencyCode doc.currency_code if doc.currency_code

            build_payee(xml, doc.payee) if doc.payee

            build_payment_means(xml, doc.payment_instructions) if doc.payment_instructions

            doc.tax_breakdown&.subtotals&.each_with_index do |sub, index|
              build_tax_subtotal(xml, sub, doc, first: index.zero?)
            end

            period = doc.delivery&.invoicing_period
            build_period(xml, period.start_date, period.end_date) if period&.start_date || period&.end_date

            doc.allowance_charges.each { |ac| build_allowance_charge(xml, ac) }

            if doc.payment_terms || doc.due_date || debit&.mandate_reference
              xml["ram"].SpecifiedTradePaymentTerms do
                xml["ram"].Description doc.payment_terms if doc.payment_terms
                if doc.due_date
                  xml["ram"].DueDateDateTime { date_time_string(xml, doc.due_date) }
                end
                xml["ram"].DirectDebitMandateID debit.mandate_reference if debit&.mandate_reference
              end
            end

            build_monetary_total(xml, doc.monetary_totals, doc.tax_breakdown, doc.currency_code, doc.tax_currency_code) if doc.monetary_totals

            # At most one, see Limits::PRECEDING_INVOICES
            build_preceding_invoice(xml, doc.preceding_invoices.first) if doc.preceding_invoices.any?

            if doc.buyer_accounting_reference
              xml["ram"].ReceivableSpecifiedTradeAccountingAccount do
                xml["ram"].ID doc.buyer_accounting_reference
              end
            end
          end
        end

        def build_preceding_invoice(xml, preceding)
          xml["ram"].InvoiceReferencedDocument do
            xml["ram"].IssuerAssignedID preceding.number if preceding.number
            if preceding.issue_date
              xml["ram"].FormattedIssueDateTime { date_time_string(xml, preceding.issue_date, prefix: "qdt") }
            end
          end
        end

        # Invoicing period (BG-14) or invoice line period (BG-26)
        def build_period(xml, start_date, end_date)
          xml["ram"].BillingSpecifiedPeriod do
            xml["ram"].StartDateTime { date_time_string(xml, start_date) } if start_date
            xml["ram"].EndDateTime { date_time_string(xml, end_date) } if end_date
          end
        end

        # One payment means per credit transfer (BG-17), at least one, each with
        # the payment means code, see PAYMENT_MEANS. The first has the payment
        # means text (BT-82), the card (BG-18) and the debited account (BT-91)
        def build_payment_means(xml, payment)
          credit_transfers = payment.credit_transfers.empty? ? [nil] : payment.credit_transfers
          credit_transfers.each_with_index do |credit_transfer, index|
            xml["ram"].SpecifiedTradeSettlementPaymentMeans do
              xml["ram"].TypeCode payment.payment_means_code if payment.payment_means_code
              build_first_payment_means(xml, payment) if index.zero?
              build_credit_transfer(xml, credit_transfer) if credit_transfer&.account_id
            end
          end
        end

        def build_first_payment_means(xml, payment)
          xml["ram"].Information payment.payment_means_text if payment.payment_means_text
          card = payment.payment_card
          if card&.account_id
            xml["ram"].ApplicableTradeSettlementFinancialCard do
              xml["ram"].ID card.account_id
              xml["ram"].CardholderName card.holder_name if card.holder_name
            end
          end
          if payment.direct_debit&.debited_account_id
            xml["ram"].PayerPartyDebtorFinancialAccount do
              xml["ram"].IBANID payment.direct_debit.debited_account_id
            end
          end
        end

        def build_credit_transfer(xml, credit_transfer)
          xml["ram"].PayeePartyCreditorFinancialAccount do
            iban = iban?(xml.doc.clean(credit_transfer.account_id, "the payment account identifier (BT-84)"))
            xml["ram"].IBANID credit_transfer.account_id if iban
            xml["ram"].AccountName credit_transfer.account_name if credit_transfer.account_name
            xml["ram"].ProprietaryID credit_transfer.account_id unless iban
          end
          if credit_transfer.payment_service_provider_id
            xml["ram"].PayeeSpecifiedCreditorFinancialInstitution do
              xml["ram"].BICID credit_transfer.payment_service_provider_id
            end
          end
        end

        def iban?(account_id)
          account_id.to_s.gsub(/\s/, "").match?(IBAN)
        end

        # With the VAT point date (BT-7) in the first entry, as CII-SR-461
        # allows one, and its code (BT-8) in each, the one value CII-SR-462 allows
        def build_tax_subtotal(xml, sub, doc, first:)
          xml["ram"].ApplicableTradeTax do
            xml["ram"].CalculatedAmount decimal(sub.tax_amount) if sub.tax_amount
            xml["ram"].TypeCode "VAT"
            xml["ram"].ExemptionReason sub.exemption_reason if sub.exemption_reason
            xml["ram"].BasisAmount decimal(sub.taxable_amount) if sub.taxable_amount
            xml["ram"].CategoryCode sub.category_code if sub.category_code
            xml["ram"].ExemptionReasonCode sub.exemption_reason_code if sub.exemption_reason_code
            if first && doc.tax_point_date
              xml["ram"].TaxPointDate do
                xml["udt"].DateString(doc.tax_point_date.strftime("%Y%m%d"), format: DATE_FORMAT)
              end
            end
            xml["ram"].DueDateTypeCode cii_tax_point_date_code(doc.tax_point_date_code) if doc.tax_point_date_code
            xml["ram"].RateApplicablePercent decimal(sub.percent) if sub.percent
          end
        end

        # BT-8 in the code CII has for it, see TAX_POINT_DATE_CODES. A code in
        # neither list is written as it is
        def cii_tax_point_date_code(code)
          TAX_POINT_DATE_CODES.key(code.to_s.strip) || code
        end

        # BT-110 in the currency the model states, else in the invoice currency
        # (BT-5); BT-111 in the VAT accounting currency (BT-6)
        def build_monetary_total(xml, totals, tax_breakdown, currency_code, tax_currency_code)
          xml["ram"].SpecifiedTradeSettlementHeaderMonetarySummation do
            xml["ram"].LineTotalAmount decimal(totals.line_extension_amount) if totals.line_extension_amount
            xml["ram"].ChargeTotalAmount decimal(totals.charge_total_amount) if totals.charge_total_amount
            xml["ram"].AllowanceTotalAmount decimal(totals.allowance_total_amount) if totals.allowance_total_amount
            xml["ram"].TaxBasisTotalAmount decimal(totals.tax_exclusive_amount) if totals.tax_exclusive_amount
            if tax_breakdown&.tax_amount
              xml["ram"].TaxTotalAmount(decimal(tax_breakdown.tax_amount),
                currencyID: tax_breakdown.currency_code || currency_code)
            end
            if tax_currency_code && tax_breakdown&.tax_amount_in_tax_currency
              xml["ram"].TaxTotalAmount(decimal(tax_breakdown.tax_amount_in_tax_currency),
                currencyID: tax_currency_code)
            end
            xml["ram"].RoundingAmount decimal(totals.payable_rounding_amount) if totals.payable_rounding_amount
            xml["ram"].GrandTotalAmount decimal(totals.tax_inclusive_amount) if totals.tax_inclusive_amount
            xml["ram"].TotalPrepaidAmount decimal(totals.prepaid_amount) if totals.prepaid_amount
            xml["ram"].DuePayableAmount decimal(totals.payable_amount) if totals.payable_amount
          end
        end

        def build_allowance_charge(xml, ac)
          xml["ram"].SpecifiedTradeAllowanceCharge do
            unless ac.charge_indicator.nil?
              xml["ram"].ChargeIndicator { xml["udt"].Indicator ac.charge_indicator.to_s }
            end
            xml["ram"].CalculationPercent decimal(ac.multiplier_factor) if ac.multiplier_factor
            xml["ram"].BasisAmount decimal(ac.base_amount) if ac.base_amount
            xml["ram"].ActualAmount decimal(ac.amount) if ac.amount
            xml["ram"].ReasonCode ac.reason_code if ac.reason_code
            xml["ram"].Reason ac.reason if ac.reason
            if ac.tax_category_code
              xml["ram"].CategoryTradeTax do
                xml["ram"].TypeCode "VAT"
                xml["ram"].CategoryCode ac.tax_category_code
                xml["ram"].RateApplicablePercent decimal(ac.tax_percent) if ac.tax_percent
              end
            end
          end
        end

        def build_line_item(xml, line)
          xml["ram"].IncludedSupplyChainTradeLineItem do
            xml["ram"].AssociatedDocumentLineDocument do
              xml["ram"].LineID line.id if line.id
              if line.note
                xml["ram"].IncludedNote do
                  xml["ram"].Content line.note
                end
              end
            end

            build_item(xml, line.item) if line.item

            xml["ram"].SpecifiedLineTradeAgreement do
              if line.purchase_order_line_reference
                xml["ram"].BuyerOrderReferencedDocument do
                  xml["ram"].LineID line.purchase_order_line_reference
                end
              end
              build_gross_price(xml, line.price) if line.price&.gross_amount
              if line.price
                xml["ram"].NetPriceProductTradePrice do
                  xml["ram"].ChargeAmount decimal(line.price.amount) if line.price.amount
                  if line.price.base_quantity
                    attrs = {}
                    attrs[:unitCode] = line.price.base_quantity_unit_code if line.price.base_quantity_unit_code
                    xml["ram"].BasisQuantity(decimal(line.price.base_quantity), attrs)
                  end
                end
              end
            end

            xml["ram"].SpecifiedLineTradeDelivery do
              if line.invoiced_quantity
                xml["ram"].BilledQuantity(decimal(line.invoiced_quantity), {unitCode: line.unit_code}.compact)
              end
            end

            xml["ram"].SpecifiedLineTradeSettlement do
              if line.item&.tax_category
                xml["ram"].ApplicableTradeTax do
                  xml["ram"].TypeCode "VAT"
                  xml["ram"].CategoryCode line.item.tax_category
                  xml["ram"].RateApplicablePercent decimal(line.item.tax_percent) if line.item.tax_percent
                end
              end

              build_period(xml, line.period_start_date, line.period_end_date) if line.period_start_date || line.period_end_date
              line.allowance_charges.each { |ac| build_line_allowance_charge(xml, ac) }

              xml["ram"].SpecifiedTradeSettlementLineMonetarySummation do
                xml["ram"].LineTotalAmount decimal(line.line_extension_amount) if line.line_extension_amount
              end

              if line.object_identifier
                build_object_identifier(xml, Document::Identifier.new(value: line.object_identifier,
                  scheme: line.object_identifier_scheme, scheme_version: nil))
              end

              if line.buyer_accounting_reference
                xml["ram"].ReceivableSpecifiedTradeAccountingAccount do
                  xml["ram"].ID line.buyer_accounting_reference
                end
              end
            end
          end
        end

        # The gross price (BT-148) with the item price discount (BT-147) as an
        # allowance of it; Peppol R044 allows no charge there. Prices, not
        # amounts: no business rule limits their decimals
        def build_gross_price(xml, price)
          xml["ram"].GrossPriceProductTradePrice do
            xml["ram"].ChargeAmount decimal(price.gross_amount)
            if price.discount_amount
              xml["ram"].AppliedTradeAllowanceCharge do
                xml["ram"].ChargeIndicator do
                  xml["udt"].Indicator "false"
                end
                xml["ram"].ActualAmount decimal(price.discount_amount)
              end
            end
          end
        end

        # Like {#build_allowance_charge}, without the VAT category, which the
        # line has in its settlement
        def build_line_allowance_charge(xml, ac)
          xml["ram"].SpecifiedTradeAllowanceCharge do
            unless ac.charge_indicator.nil?
              xml["ram"].ChargeIndicator { xml["udt"].Indicator ac.charge_indicator.to_s }
            end
            xml["ram"].CalculationPercent decimal(ac.multiplier_factor) if ac.multiplier_factor
            xml["ram"].BasisAmount decimal(ac.base_amount) if ac.base_amount
            xml["ram"].ActualAmount decimal(ac.amount) if ac.amount
            xml["ram"].ReasonCode ac.reason_code if ac.reason_code
            xml["ram"].Reason ac.reason if ac.reason
          end
        end

        # The invoiced object identifier (BT-18) or the line object identifier
        # (BT-128): an additional referenced document with type code 130 and
        # the scheme as ram:ReferenceTypeCode (BR-CL-07)
        def build_object_identifier(xml, identifier)
          xml["ram"].AdditionalReferencedDocument do
            xml["ram"].IssuerAssignedID identifier.value
            xml["ram"].TypeCode INVOICED_OBJECT_IDENTIFIER_TYPE_CODE
            xml["ram"].ReferenceTypeCode identifier.scheme if identifier.scheme
          end
        end

        def build_item(xml, item)
          xml["ram"].SpecifiedTradeProduct do
            if item.standard_identifier
              attrs = {}
              attrs[:schemeID] = item.standard_identifier.scheme if item.standard_identifier.scheme
              xml["ram"].GlobalID(item.standard_identifier.value, attrs)
            end
            xml["ram"].SellerAssignedID item.sellers_identifier if item.sellers_identifier
            xml["ram"].BuyerAssignedID item.buyers_identifier if item.buyers_identifier
            xml["ram"].Name item.name if item.name
            xml["ram"].Description item.description if item.description
            item.item_attributes.each do |attribute|
              xml["ram"].ApplicableProductCharacteristic do
                xml["ram"].Description attribute.name if attribute.name
                xml["ram"].Value attribute.value if attribute.value
              end
            end
            item.classifications.each { |classification| build_classification(xml, classification) }
            if item.origin_country_code
              xml["ram"].OriginTradeCountry do
                xml["ram"].ID item.origin_country_code
              end
            end
          end
        end

        # BT-158 with its scheme (BT-158-1) and scheme version (BT-158-2)
        def build_classification(xml, classification)
          attrs = {}
          attrs[:listID] = classification.scheme if classification.scheme
          attrs[:listVersionID] = classification.scheme_version if classification.scheme_version
          xml["ram"].DesignatedProductClassification do
            xml["ram"].ClassCode(classification.value, attrs)
          end
        end

        # Date in format 102 (CCYYMMDD), the only one EN 16931 allows in CII
        def date_time_string(xml, date, prefix: "udt")
          xml[prefix].DateTimeString(date.strftime("%Y%m%d"), format: DATE_FORMAT)
        end
      end
    end
  end
end
