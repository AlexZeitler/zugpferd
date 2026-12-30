require "nokogiri"
require_relative "mapping"
require_relative "../rules/code_list"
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
      SYNTAX = SyntaxBinding::UBL_2_1

      # @param strict [Boolean] raise for what would make the document fail
      #   the Schematron of EN 16931, instead of writing it: amounts with more
      #   than two decimals, as from a calculation with Floats (BR-DEC-01 to
      #   BR-DEC-28), and codes that are not in their code list, such as "Stk"
      #   as a unit code (BR-CL-01 to BR-CL-26, see {Rules::CodeList})
      def initialize(strict: false)
        @strict = strict
      end

      # Serializes a billing document to UBL 2.1 XML. A document whose type
      # code (BT-3) denotes a credit note becomes a <CreditNote>, see
      # {Model::DocumentTypes::CREDIT_NOTE_CODES}; all others an <Invoice>.
      #
      # @param document [Model::BillingDocument, #to_billing_document] the
      #   document to serialize, or one that converts to it, such as an
      #   {Builder::BillingDocument}
      # @return [String] UTF-8 encoded XML string
      # @raise [Zugpferd::UnwritableValueError] if a credit note has a due date (BT-9) but
      #   no payment instructions (BG-16), if the payment account name (BT-85) or the
      #   payment service provider identifier (BT-86) comes without the account (BT-84), if
      #   the payment card holder name (BT-88) comes without the card number (BT-87), or if
      #   a seller identifier (BT-29) or the payee identifier (BT-60) has the scheme SEPA
      # @raise [Zugpferd::StrictError] with +strict: true+, if an amount has more
      #   than two decimals or a code is not in its code list; it holds every
      #   such value
      def write(document)
        document = document.to_billing_document if document.respond_to?(:to_billing_document)
        @credit_note = Model::DocumentTypes.credit_note?(document.type_code)
        check_due_date(document)
        check_payment_account(document.payment_instructions, SyntaxBinding::UBL_2_1)
        check_payment_card(document.payment_instructions, SyntaxBinding::UBL_2_1)
        check_party_identifiers(document)
        @strict_findings = []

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
        raise_strict_findings
        builder.to_xml
      end

      private

      # A credit note has no cbc:DueDate, see {#build_payment_means}
      def check_due_date(doc)
        return unless @credit_note && doc.due_date && doc.payment_instructions.nil?

        raise UnwritableValueError.new("BT-9", syntax: SyntaxBinding::UBL_2_1,
          limit: "a credit note has a place for the due date only in the payment instructions (BG-16), " \
                 "and the document has none",
          ways_out: ["add payment instructions (BG-16) with a payment means code (BT-81)", "write CII"])
      end

      # A seller identifier (BT-29) or payee identifier (BT-60) with the
      # scheme SEPA would be read as the creditor identifier (BT-90), which
      # UBL writes at the same place
      def check_party_identifiers(doc)
        identifiers = {"BT-29" => doc.seller&.identifiers || [], "BT-60" => [doc.payee&.identifier].compact}
        business_term, = identifiers.find do |_term, list|
          list.any? { |identifier| identifier.scheme == CREDITOR_REFERENCE_SCHEME }
        end
        return unless business_term

        party = (business_term == "BT-29") ? "seller" : "payee"
        raise UnwritableValueError.new(business_term, syntax: SyntaxBinding::UBL_2_1,
          limit: "UBL writes a #{party} identifier with the scheme #{CREDITOR_REFERENCE_SCHEME} where it writes " \
                 "the bank assigned creditor identifier (BT-90), and a recipient would read it as such",
          ways_out: ["set the creditor identifier as creditor_reference_id of the direct debit (BG-19)",
            "write CII"])
      end

      def build_document(xml, doc)
        xml["cbc"].CustomizationID doc.customization_id if doc.customization_id
        xml["cbc"].ProfileID doc.profile_id if doc.profile_id
        xml["cbc"].ID doc.number
        xml["cbc"].IssueDate format_date(doc.issue_date)
        # The XSD puts the VAT point date (BT-7) after the notes in an
        # Invoice, before the type code in a CreditNote
        if @credit_note
          build_tax_point_date(xml, doc)
          xml["cbc"].CreditNoteTypeCode format_code(doc.type_code, Rules::CodeList::INVOICE_TYPE, "BT-3")
          build_notes(xml, doc.notes)
        else
          xml["cbc"].DueDate format_date(doc.due_date) if doc.due_date
          xml["cbc"].InvoiceTypeCode format_code(doc.type_code, Rules::CodeList::INVOICE_TYPE, "BT-3")
          build_notes(xml, doc.notes)
          build_tax_point_date(xml, doc)
        end
        xml["cbc"].DocumentCurrencyCode format_code(doc.currency_code, Rules::CodeList::INVOICE_CURRENCY, "BT-5")
        xml["cbc"].TaxCurrencyCode format_code(doc.tax_currency_code, Rules::CodeList::TAX_CURRENCY, "BT-6") if doc.tax_currency_code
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
          subject_code = format_code(note.subject_code, Rules::CodeList::NOTE_SUBJECT, "BT-21")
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
          build_identifier(xml, "ID", identifier, Rules::CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-18-1")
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
              build_identifier(xml, "ID", payee.identifier, Rules::CodeList::PARTY_IDENTIFIER_SCHEME, "BT-60-1")
            end
          end
          build_creditor_reference(xml, creditor_reference_id) if creditor_reference_id
          xml["cac"].PartyName do
            xml["cbc"].Name payee.name
          end
          if payee.legal_registration_id
            xml["cac"].PartyLegalEntity do
              build_identifier(xml, "CompanyID", payee.legal_registration_id, Rules::CodeList::LEGAL_REGISTRATION_SCHEME, "BT-61-1")
            end
          end
        end
      end

      # BG-11. The UBL syntax rules allow nothing else in it (UBL-CR-296 to UBL-CR-341)
      def build_tax_representative(xml, representative)
        xml["cac"].TaxRepresentativeParty do
          xml["cac"].PartyName do
            xml["cbc"].Name representative.name
          end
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

      def build_creditor_reference(xml, creditor_reference_id)
        xml["cac"].PartyIdentification do
          xml["cbc"].ID(creditor_reference_id, schemeID: CREDITOR_REFERENCE_SCHEME)
        end
      end

      # Seller-only terms are written only for the seller
      def build_party(xml, party, identifiers, creditor_reference_id: nil, seller: false)
        xml["cac"].Party do
          build_identifier(xml, "EndpointID", party.electronic_address, Rules::CodeList::ELECTRONIC_ADDRESS_SCHEME, seller ? "BT-34-1" : "BT-49-1") if party.electronic_address

          identifiers.each do |identifier|
            xml["cac"].PartyIdentification do
              build_identifier(xml, "ID", identifier, Rules::CodeList::PARTY_IDENTIFIER_SCHEME, seller ? "BT-29-1" : "BT-46-1")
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
            xml["cbc"].RegistrationName party.name
            if party.legal_registration_id
              build_identifier(xml, "CompanyID", party.legal_registration_id, Rules::CodeList::LEGAL_REGISTRATION_SCHEME, seller ? "BT-30-1" : "BT-47-1")
            end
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
          xml["cbc"].IdentificationCode format_code(addr.country_code, Rules::CodeList::COUNTRY, country_term)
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
          xml["cbc"].DescriptionCode format_code(tax_point_date_code, Rules::CodeList::TAX_POINT_DATE, "BT-8") if tax_point_date_code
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
                attrs[:mimeCode] = format_code(ad.mime_code, Rules::CodeList::MIME, "BT-125-1") if ad.mime_code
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

      # BG-13 but the invoicing period (BG-14), which is cac:InvoicePeriod of
      # the document, see {#build_invoice_period}
      def build_delivery(xml, delivery)
        return unless delivery.actual_delivery_date || delivery.location_identifier ||
          delivery.deliver_to_address || delivery.party_name

        xml["cac"].Delivery do
          xml["cbc"].ActualDeliveryDate format_date(delivery.actual_delivery_date) if delivery.actual_delivery_date
          if delivery.location_identifier || delivery.deliver_to_address
            xml["cac"].DeliveryLocation do
              build_identifier(xml, "ID", delivery.location_identifier, Rules::CodeList::LOCATION_IDENTIFIER_SCHEME, "BT-71-1") if delivery.location_identifier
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
        code = format_code(payment.payment_means_code, Rules::CodeList::PAYMENT_MEANS, "BT-81")
        # The payment means text (BT-82) is the name of the code
        attrs = {}
        attrs[:name] = payment.payment_means_text if first && payment.payment_means_text
        xml["cbc"].PaymentMeansCode(code, attrs)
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
                xml["cbc"].ID format_code(sub.category_code, Rules::CodeList::VAT_CATEGORY, "BT-118")
                xml["cbc"].Percent format_decimal(sub.percent) if sub.percent
                xml["cbc"].TaxExemptionReasonCode format_code(sub.exemption_reason_code, Rules::CodeList::VAT_EXEMPTION_REASON, "BT-121") if sub.exemption_reason_code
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
          xml["cbc"].AllowanceChargeReasonCode format_code(ac.reason_code, ac.charge? ? Rules::CodeList::CHARGE_REASON : Rules::CodeList::ALLOWANCE_REASON, allowance_charge_term(ac, :reason_code)) if ac.reason_code
          xml["cbc"].AllowanceChargeReason ac.reason if ac.reason
          xml["cbc"].MultiplierFactorNumeric format_decimal(ac.multiplier_factor) if ac.multiplier_factor
          xml["cbc"].Amount(format_amount(ac.amount, allowance_charge_term(ac, :amount)), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_amount(ac.base_amount, allowance_charge_term(ac, :base_amount)), currencyID: currency_code) if ac.base_amount
          if ac.tax_category_code
            xml["cac"].TaxCategory do
              xml["cbc"].ID format_code(ac.tax_category_code, Rules::CodeList::VAT_CATEGORY, allowance_charge_term(ac, :tax_category_code))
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
            unitCode: format_code(line.unit_code, Rules::CodeList::UNIT, "BT-130"))
          xml["cbc"].LineExtensionAmount(format_amount(line.line_extension_amount, "BT-131"),
            currencyID: currency_code)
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
        attrs[:schemeID] = format_code(line.object_identifier_scheme, Rules::CodeList::OBJECT_IDENTIFIER_SCHEME, "BT-128-1") if line.object_identifier_scheme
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
          xml["cbc"].AllowanceChargeReasonCode format_code(ac.reason_code, ac.charge? ? Rules::CodeList::CHARGE_REASON : Rules::CodeList::ALLOWANCE_REASON, allowance_charge_term(ac, :reason_code)) if ac.reason_code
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
              build_identifier(xml, "ID", item.standard_identifier, Rules::CodeList::ITEM_IDENTIFIER_SCHEME, "BT-157-1")
            end
          end
          if item.origin_country_code
            xml["cac"].OriginCountry do
              xml["cbc"].IdentificationCode format_code(item.origin_country_code, Rules::CodeList::ORIGIN_COUNTRY, "BT-159")
            end
          end
          item.classifications.each { |classification| build_classification(xml, classification) }
          if item.tax_category
            xml["cac"].ClassifiedTaxCategory do
              xml["cbc"].ID format_code(item.tax_category, Rules::CodeList::LINE_VAT_CATEGORY, "BT-151")
              xml["cbc"].Percent format_decimal(item.tax_percent) if item.tax_percent
              xml["cac"].TaxScheme do
                xml["cbc"].ID "VAT"
              end
            end
          end
          item.item_attributes.each do |attribute|
            xml["cac"].AdditionalItemProperty do
              xml["cbc"].Name attribute.name
              xml["cbc"].Value attribute.value
            end
          end
        end
      end

      # BT-158 with its scheme (BT-158-1) and scheme version (BT-158-2)
      def build_classification(xml, classification)
        attrs = {}
        attrs[:listID] = format_code(classification.scheme, Rules::CodeList::ITEM_CLASSIFICATION_SCHEME, "BT-158-1") if classification.scheme
        attrs[:listVersionID] = classification.scheme_version if classification.scheme_version
        xml["cac"].CommodityClassification do
          xml["cbc"].ItemClassificationCode(classification.value, attrs)
        end
      end

      def build_price(xml, price, currency_code)
        xml["cac"].Price do
          xml["cbc"].PriceAmount(format_decimal(price.amount), currencyID: currency_code)
          if price.base_quantity
            attrs = {}
            attrs[:unitCode] = format_code(price.base_quantity_unit_code, Rules::CodeList::UNIT, "BT-150") if price.base_quantity_unit_code
            xml["cbc"].BaseQuantity(format_decimal(price.base_quantity), attrs)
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
          xml["cbc"].Amount(format_decimal(price.discount_amount || 0), currencyID: currency_code)
          xml["cbc"].BaseAmount(format_decimal(price.gross_amount), currencyID: currency_code) if price.gross_amount
        end
      end
    end
  end
end
