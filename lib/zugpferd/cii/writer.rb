require "nokogiri"
require_relative "mapping"
require_relative "code_lists"
require_relative "../value_formatter"
require_relative "../payment_account_check"
require_relative "../sanitizing_document"

module Zugpferd
  module CII
    # Writes a billing document to UN/CEFACT CII CrossIndustryInvoice XML.
    #
    # @example
    #   xml = Zugpferd::CII::Writer.new.write(document)
    class Writer
      include Mapping
      include ValueFormatter
      include PaymentAccountCheck

      # Country code, check digits and up to 30 letters and digits, e.g. in groups of four.
      # The check digits are not verified: an IBAN with a typo is still meant as one, and
      # validators report it.
      IBAN = /\A[A-Z]{2}\d{2}[A-Z0-9]{11,30}\z/i
      private_constant :IBAN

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

      # Serializes a billing document to CII D16B XML.
      #
      # @param document [Model::BillingDocument, #to_billing_document] the
      #   document to serialize, or one that converts to it, such as an
      #   {Outgoing::BillingDocument}
      # @return [String] UTF-8 encoded XML string
      # @raise [Zugpferd::UnwritableValueError] if there is more than one preceding invoice
      #   (BG-3), if the payment account name (BT-85) or the payment service provider
      #   identifier (BT-86) comes without the account (BT-84), if the payment card holder
      #   name (BT-88) comes without the card number (BT-87), or if a VAT breakdown
      #   entry (BG-23) or a document level allowance or charge (BG-20/BG-21) is in
      #   another currency than the invoice (BT-5)
      # @raise [Zugpferd::StrictError] with +strict: true+, if an amount has more
      #   than two decimals or a code is not in its code list; it holds every
      #   such value
      def write(document)
        document = document.to_billing_document if document.respond_to?(:to_billing_document)
        check_preceding_invoices(document)
        check_currencies(document)
        check_payment_account(document.payment_instructions, "CII")
        check_payment_card(document.payment_instructions, "CII")
        @strict_findings = []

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
        raise_strict_findings
        builder.to_xml
      end

      private

      # The schema allows a single ram:InvoiceReferencedDocument
      def check_preceding_invoices(doc)
        count = doc.preceding_invoices.size
        return if count <= 1

        raise UnwritableValueError.new("BG-3", syntax: "CII",
          limit: "CII has a place for one preceding invoice, and the document has #{count}",
          ways_out: ["keep one and name the others in the note (BT-22)", "write UBL"])
      end

      # CII states the currency of the VAT totals only. The amounts of the VAT
      # breakdown and of the allowances and charges are in the invoice
      # currency (BT-5), so one in another currency has no place
      def check_currencies(doc)
        entries = doc.allowance_charges.map { |entry| ["BG-20/BG-21", entry.currency_code] }
        entries += doc.tax_breakdown.subtotals.map { |entry| ["BG-23", entry.currency_code] } if doc.tax_breakdown
        business_term, currency = entries.find { |_term, code| code && code != doc.currency_code }
        return unless business_term

        raise UnwritableValueError.new(business_term, syntax: "CII",
          limit: "CII writes these amounts in the invoice currency (BT-5) #{doc.currency_code}, " \
                 "and the document has one in #{currency}",
          ways_out: ["convert the amount to #{doc.currency_code}", "write UBL"])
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
          xml["ram"].ID doc.number
          xml["ram"].TypeCode format_code(doc.type_code, "BR-CL-01", "BT-3")
          xml["ram"].IssueDateTime { date_time_string(xml, doc.issue_date) }
          if doc.note
            xml["ram"].IncludedNote do
              xml["ram"].Content doc.note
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
          xml["ram"].IssuerAssignedID ad.id
          xml["ram"].URIID ad.external_uri if ad.external_uri
          xml["ram"].TypeCode ADDITIONAL_DOCUMENT_TYPE_CODE
          xml["ram"].Name ad.description if ad.description
          if ad.content
            attrs = {}
            attrs[:mimeCode] = format_code(ad.mime_code, "BR-CL-24", "BT-125-1") if ad.mime_code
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

      # Seller-only terms are written only for the seller
      def build_party(xml, element_name, party, identifiers, seller: false)
        xml["ram"].send(element_name) do
          with_scheme, without_scheme = identifiers.partition(&:scheme)
          without_scheme.each { |identifier| xml["ram"].ID identifier.value }
          with_scheme.each do |identifier|
            xml["ram"].GlobalID(identifier.value,
              schemeID: format_code(identifier.scheme, "BR-CL-10", seller ? "BT-29-1" : "BT-46-1"))
          end

          xml["ram"].Name party.name

          xml["ram"].Description party.legal_form if seller && party.legal_form

          if party.legal_registration_id || party.trading_name
            xml["ram"].SpecifiedLegalOrganization do
              xml["ram"].ID party.legal_registration_id if party.legal_registration_id
              xml["ram"].TradingBusinessName party.trading_name if party.trading_name
            end
          end

          build_contact(xml, party.contact) if party.contact

          build_postal_address(xml, party.postal_address, seller ? "BT-40" : "BT-55") if party.postal_address

          if party.electronic_address
            xml["ram"].URIUniversalCommunication do
              attrs = {}
              attrs[:schemeID] = format_code(party.electronic_address.scheme, "BR-CL-25", seller ? "BT-34-1" : "BT-49-1") if party.electronic_address.scheme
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
          xml["ram"].CountryID format_code(addr.country_code, "BR-CL-14", country_term)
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

      def build_delivery(xml, doc)
        xml["ram"].ApplicableHeaderTradeDelivery do
          if doc.deliver_to_address
            xml["ram"].ShipToTradeParty do
              build_postal_address(xml, doc.deliver_to_address, "BT-80")
            end
          end
          if doc.delivery_date
            xml["ram"].ActualDeliverySupplyChainEvent do
              xml["ram"].OccurrenceDateTime { date_time_string(xml, doc.delivery_date) }
            end
          end
        end
      end

      def build_settlement(xml, doc)
        xml["ram"].ApplicableHeaderTradeSettlement do
          if doc.payment_instructions&.creditor_reference_id
            xml["ram"].CreditorReferenceID doc.payment_instructions.creditor_reference_id
          end

          if doc.payment_instructions&.payment_id
            xml["ram"].PaymentReference doc.payment_instructions.payment_id
          end

          xml["ram"].TaxCurrencyCode format_code(doc.tax_currency_code, "BR-CL-05", "BT-6") if doc.tax_currency_code
          xml["ram"].InvoiceCurrencyCode format_code(doc.currency_code, "BR-CL-04", "BT-5")

          build_payment_means(xml, doc.payment_instructions) if doc.payment_instructions

          doc.tax_breakdown&.subtotals&.each do |sub|
            build_tax_subtotal(xml, sub)
          end

          if doc.invoicing_period_start_date || doc.invoicing_period_end_date
            build_period(xml, doc.invoicing_period_start_date, doc.invoicing_period_end_date)
          end

          doc.allowance_charges.each { |ac| build_allowance_charge(xml, ac) }

          if doc.payment_terms || doc.due_date || doc.payment_instructions&.mandate_reference
            xml["ram"].SpecifiedTradePaymentTerms do
              xml["ram"].Description doc.payment_terms if doc.payment_terms
              if doc.due_date
                xml["ram"].DueDateDateTime { date_time_string(xml, doc.due_date) }
              end
              xml["ram"].DirectDebitMandateID doc.payment_instructions.mandate_reference if doc.payment_instructions&.mandate_reference
            end
          end

          build_monetary_total(xml, doc.monetary_totals, doc.tax_breakdown, doc.currency_code, doc.tax_currency_code) if doc.monetary_totals

          # At most one, see #check_preceding_invoices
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
          xml["ram"].IssuerAssignedID preceding.number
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

      def build_payment_means(xml, payment)
        xml["ram"].SpecifiedTradeSettlementPaymentMeans do
          xml["ram"].TypeCode format_code(payment.payment_means_code, "BR-CL-16", "BT-81")
          if payment.card_account_id
            xml["ram"].ApplicableTradeSettlementFinancialCard do
              xml["ram"].ID payment.card_account_id
              xml["ram"].CardholderName payment.card_holder_name if payment.card_holder_name
            end
          end
          if payment.debited_account_id
            xml["ram"].PayerPartyDebtorFinancialAccount do
              xml["ram"].IBANID payment.debited_account_id
            end
          end
          if payment.account_id
            xml["ram"].PayeePartyCreditorFinancialAccount do
              iban = iban?(xml.doc.clean(payment.account_id, "the payment account identifier (BT-84)"))
              xml["ram"].IBANID payment.account_id if iban
              xml["ram"].AccountName payment.account_name if payment.account_name
              xml["ram"].ProprietaryID payment.account_id unless iban
            end
            if payment.payment_service_provider_id
              xml["ram"].PayeeSpecifiedCreditorFinancialInstitution do
                xml["ram"].BICID payment.payment_service_provider_id
              end
            end
          end
        end
      end

      def iban?(account_id)
        account_id.to_s.gsub(/\s/, "").match?(IBAN)
      end

      def build_tax_subtotal(xml, sub)
        xml["ram"].ApplicableTradeTax do
          xml["ram"].CalculatedAmount format_amount(sub.tax_amount, "BT-117")
          xml["ram"].TypeCode "VAT"
          xml["ram"].ExemptionReason sub.exemption_reason if sub.exemption_reason
          xml["ram"].BasisAmount format_amount(sub.taxable_amount, "BT-116")
          xml["ram"].CategoryCode format_code(sub.category_code, "BR-CL-17", "BT-118")
          xml["ram"].ExemptionReasonCode format_code(sub.exemption_reason_code, "BR-CL-22", "BT-121") if sub.exemption_reason_code
          xml["ram"].RateApplicablePercent format_decimal(sub.percent) if sub.percent
        end
      end

      # BT-110 in the currency the model states, else in the invoice currency
      # (BT-5); BT-111 in the VAT accounting currency (BT-6)
      def build_monetary_total(xml, totals, tax_breakdown, currency_code, tax_currency_code)
        xml["ram"].SpecifiedTradeSettlementHeaderMonetarySummation do
          xml["ram"].LineTotalAmount format_amount(totals.line_extension_amount, "BT-106")
          xml["ram"].ChargeTotalAmount format_amount(totals.charge_total_amount, "BT-108") if totals.charge_total_amount
          xml["ram"].AllowanceTotalAmount format_amount(totals.allowance_total_amount, "BT-107") if totals.allowance_total_amount
          xml["ram"].TaxBasisTotalAmount format_amount(totals.tax_exclusive_amount, "BT-109")
          if tax_breakdown
            xml["ram"].TaxTotalAmount(format_amount(tax_breakdown.tax_amount, "BT-110"),
              currencyID: format_currency(tax_breakdown.currency_code, currency_code, "BT-110"))
          end
          if tax_currency_code && tax_breakdown&.tax_amount_in_tax_currency
            xml["ram"].TaxTotalAmount(format_amount(tax_breakdown.tax_amount_in_tax_currency, "BT-111"),
              currencyID: tax_currency_code)
          end
          xml["ram"].RoundingAmount format_amount(totals.payable_rounding_amount, "BT-114") if totals.payable_rounding_amount
          xml["ram"].GrandTotalAmount format_amount(totals.tax_inclusive_amount, "BT-112")
          xml["ram"].TotalPrepaidAmount format_amount(totals.prepaid_amount, "BT-113") if totals.prepaid_amount
          xml["ram"].DuePayableAmount format_amount(totals.payable_amount, "BT-115")
        end
      end

      def build_allowance_charge(xml, ac)
        xml["ram"].SpecifiedTradeAllowanceCharge do
          xml["ram"].ChargeIndicator do
            xml["udt"].Indicator ac.charge_indicator.to_s
          end
          xml["ram"].CalculationPercent format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["ram"].BasisAmount format_amount(ac.base_amount, allowance_charge_term(ac, :base_amount)) if ac.base_amount
          xml["ram"].ActualAmount format_amount(ac.amount, allowance_charge_term(ac, :amount))
          xml["ram"].ReasonCode format_code(ac.reason_code, ac.charge? ? "BR-CL-20" : "BR-CL-19", allowance_charge_term(ac, :reason_code)) if ac.reason_code
          xml["ram"].Reason ac.reason if ac.reason
          if ac.tax_category_code
            xml["ram"].CategoryTradeTax do
              xml["ram"].TypeCode "VAT"
              xml["ram"].CategoryCode format_code(ac.tax_category_code, "BR-CL-17", allowance_charge_term(ac, :tax_category_code))
              xml["ram"].RateApplicablePercent format_decimal(ac.tax_percent) if ac.tax_percent
            end
          end
        end
      end

      def build_line_item(xml, line)
        xml["ram"].IncludedSupplyChainTradeLineItem do
          xml["ram"].AssociatedDocumentLineDocument do
            xml["ram"].LineID line.id
            if line.note
              xml["ram"].IncludedNote do
                xml["ram"].Content line.note
              end
            end
          end

          build_item(xml, line.item) if line.item

          xml["ram"].SpecifiedLineTradeAgreement do
            if line.price
              xml["ram"].NetPriceProductTradePrice do
                xml["ram"].ChargeAmount format_decimal(line.price.amount)
                if line.price.base_quantity
                  attrs = {}
                  attrs[:unitCode] = format_code(line.price.base_quantity_unit_code, "BR-CL-23", "BT-150") if line.price.base_quantity_unit_code
                  xml["ram"].BasisQuantity(format_decimal(line.price.base_quantity), attrs)
                end
              end
            end
          end

          xml["ram"].SpecifiedLineTradeDelivery do
            xml["ram"].BilledQuantity(format_decimal(line.invoiced_quantity),
              unitCode: format_code(line.unit_code, "BR-CL-23", "BT-130"))
          end

          xml["ram"].SpecifiedLineTradeSettlement do
            if line.item&.tax_category
              xml["ram"].ApplicableTradeTax do
                xml["ram"].TypeCode "VAT"
                xml["ram"].CategoryCode format_code(line.item.tax_category, "BR-CL-18", "BT-151")
                xml["ram"].RateApplicablePercent format_decimal(line.item.tax_percent) if line.item.tax_percent
              end
            end

            build_period(xml, line.period_start_date, line.period_end_date) if line.period_start_date || line.period_end_date
            line.allowance_charges.each { |ac| build_line_allowance_charge(xml, ac) }

            xml["ram"].SpecifiedTradeSettlementLineMonetarySummation do
              xml["ram"].LineTotalAmount format_amount(line.line_extension_amount, "BT-131")
            end

            build_line_object_identifier(xml, line) if line.object_identifier
          end
        end
      end

      # Like {#build_allowance_charge}, without the VAT category, which the
      # line has in its settlement
      def build_line_allowance_charge(xml, ac)
        xml["ram"].SpecifiedTradeAllowanceCharge do
          xml["ram"].ChargeIndicator do
            xml["udt"].Indicator ac.charge_indicator.to_s
          end
          xml["ram"].CalculationPercent format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["ram"].BasisAmount format_amount(ac.base_amount, allowance_charge_term(ac, :base_amount)) if ac.base_amount
          xml["ram"].ActualAmount format_amount(ac.amount, allowance_charge_term(ac, :amount))
          xml["ram"].ReasonCode format_code(ac.reason_code, ac.charge? ? "BR-CL-20" : "BR-CL-19", allowance_charge_term(ac, :reason_code)) if ac.reason_code
          xml["ram"].Reason ac.reason if ac.reason
        end
      end

      def build_line_object_identifier(xml, line)
        xml["ram"].AdditionalReferencedDocument do
          xml["ram"].IssuerAssignedID line.object_identifier
          xml["ram"].TypeCode LINE_OBJECT_IDENTIFIER_TYPE_CODE
          xml["ram"].ReferenceTypeCode format_code(line.object_identifier_scheme, "BR-CL-07", "BT-128-1") if line.object_identifier_scheme
        end
      end

      def build_item(xml, item)
        xml["ram"].SpecifiedTradeProduct do
          xml["ram"].SellerAssignedID item.sellers_identifier if item.sellers_identifier
          xml["ram"].Name item.name
          xml["ram"].Description item.description if item.description
        end
      end

      # Date in format 102 (CCYYMMDD), the only one EN 16931 allows in CII
      def date_time_string(xml, date, prefix: "udt")
        xml[prefix].DateTimeString(date.strftime("%Y%m%d"), format: "102")
      end
    end
  end
end
