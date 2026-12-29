module Zugpferd
  module CII
    module Mapping
      NS = {
        "rsm" => "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100",
        "ram" => "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100",
        "udt" => "urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100",
        "qdt" => "urn:un:unece:uncefact:data:standard:QualifiedDataType:100",
      }.freeze

      # Document context
      CONTEXT = "rsm:ExchangedDocumentContext"
      DOCUMENT = "rsm:ExchangedDocument"
      TRANSACTION = "rsm:SupplyChainTradeTransaction"

      # Invoice header (BG-0)
      INVOICE = {
        number:           "#{DOCUMENT}/ram:ID",
        issue_date:       "#{DOCUMENT}/ram:IssueDateTime/udt:DateTimeString",
        type_code:        "#{DOCUMENT}/ram:TypeCode",
        note:             "#{DOCUMENT}/ram:IncludedNote/ram:Content",
        customization_id: "#{CONTEXT}/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID",
        profile_id:       "#{CONTEXT}/ram:BusinessProcessSpecifiedDocumentContextParameter/ram:ID",
      }.freeze

      # Delivery (BG-13)
      DELIVERY = "#{TRANSACTION}/ram:ApplicableHeaderTradeDelivery"
      DELIVERY_DATE = "ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString"
      # Deliver to address (BG-15), fields as in ADDRESS
      DELIVER_TO_ADDRESS = "ram:ShipToTradeParty/ram:PostalTradeAddress"

      # Settlement (contains currency, payment, tax, totals)
      SETTLEMENT = "#{TRANSACTION}/ram:ApplicableHeaderTradeSettlement"
      AGREEMENT = "#{TRANSACTION}/ram:ApplicableHeaderTradeAgreement"

      # Invoicing period (BG-14)
      BILLING_PERIOD = "ram:BillingSpecifiedPeriod"
      BILLING_PERIOD_FIELDS = {
        start_date: "ram:StartDateTime/udt:DateTimeString",
        end_date:   "ram:EndDateTime/udt:DateTimeString",
      }.freeze

      # Preceding invoice reference (BG-3), relative to the settlement node
      PRECEDING_INVOICE = "ram:InvoiceReferencedDocument"
      PRECEDING_INVOICE_FIELDS = {
        number:     "ram:IssuerAssignedID",
        issue_date: "ram:FormattedIssueDateTime/qdt:DateTimeString",
      }.freeze

      # Additional supporting documents (BG-24), relative to the agreement node
      ADDITIONAL_DOCUMENT_TYPE_CODE = "916"
      ADDITIONAL_DOCUMENT = "ram:AdditionalReferencedDocument[ram:TypeCode='#{ADDITIONAL_DOCUMENT_TYPE_CODE}']"
      ADDITIONAL_DOCUMENT_FIELDS = {
        id:           "ram:IssuerAssignedID",
        description:  "ram:Name",
        external_uri: "ram:URIID",
        content:      "ram:AttachmentBinaryObject",
      }.freeze

      INVOICE_SETTLEMENT = {
        currency_code:  "#{SETTLEMENT}/ram:InvoiceCurrencyCode",
        tax_currency_code: "#{SETTLEMENT}/ram:TaxCurrencyCode",
        buyer_reference: "#{AGREEMENT}/ram:BuyerReference",
        purchase_order_reference: "#{AGREEMENT}/ram:BuyerOrderReferencedDocument/ram:IssuerAssignedID",
        seller_order_reference: "#{AGREEMENT}/ram:SellerOrderReferencedDocument/ram:IssuerAssignedID",
        contract_reference: "#{AGREEMENT}/ram:ContractReferencedDocument/ram:IssuerAssignedID",
        project_reference: "#{AGREEMENT}/ram:SpecifiedProcuringProject/ram:ID",
        buyer_accounting_reference: "#{SETTLEMENT}/ram:ReceivableSpecifiedTradeAccountingAccount/ram:ID",
      }.freeze

      # Mandatory ram:Name of ram:SpecifiedProcuringProject, no business term in EN 16931
      PROJECT_NAME = "Project reference"

      # Seller (BG-4)
      SELLER = "#{AGREEMENT}/ram:SellerTradeParty"
      # Buyer (BG-7)
      BUYER = "#{AGREEMENT}/ram:BuyerTradeParty"

      PARTY = {
        name:                  "ram:Name",
        trading_name:          "ram:SpecifiedLegalOrganization/ram:TradingBusinessName",
        identifiers:           "ram:ID | ram:GlobalID",
        legal_registration_id: "ram:SpecifiedLegalOrganization/ram:ID",
        legal_form:            "ram:Description",
        vat_identifier:        "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='VA']",
        tax_registration_identifier: "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='FC']",
        electronic_address:    "ram:URIUniversalCommunication/ram:URIID",
      }.freeze

      # Postal address (BG-5 / BG-8)
      POSTAL_ADDRESS = "ram:PostalTradeAddress"
      ADDRESS = {
        street_name:  "ram:LineOne",
        additional_street_name: "ram:LineTwo",
        address_line_3: "ram:LineThree",
        city_name:    "ram:CityName",
        postal_zone:  "ram:PostcodeCode",
        country_subdivision: "ram:CountrySubDivisionName",
        country_code: "ram:CountryID",
      }.freeze

      # Seller contact (BG-6) and buyer contact (BG-9)
      CONTACT = "ram:DefinedTradeContact"
      CONTACT_FIELDS = {
        name:      "ram:PersonName",
        telephone: "ram:TelephoneUniversalCommunication/ram:CompleteNumber",
        email:     "ram:EmailURIUniversalCommunication/ram:URIID",
      }.freeze

      # PaymentMeans (BG-16)
      PAYMENT_MEANS = "ram:SpecifiedTradeSettlementPaymentMeans"
      PAYMENT = {
        payment_means_code: "ram:TypeCode",
        # An IBAN, or any other account. The IBAN comes first where a document has both.
        account_id:         "ram:PayeePartyCreditorFinancialAccount/ram:IBANID" \
                            " | ram:PayeePartyCreditorFinancialAccount/ram:ProprietaryID",
        account_name:       "ram:PayeePartyCreditorFinancialAccount/ram:AccountName",
        payment_service_provider_id: "ram:PayeeSpecifiedCreditorFinancialInstitution/ram:BICID",
        card_account_id:    "ram:ApplicableTradeSettlementFinancialCard/ram:ID",
        card_holder_name:   "ram:ApplicableTradeSettlementFinancialCard/ram:CardholderName",
        debited_account_id: "ram:PayerPartyDebtorFinancialAccount/ram:IBANID",
      }.freeze
      CREDITOR_REFERENCE_ID = "ram:CreditorReferenceID"
      PAYMENT_REFERENCE = "ram:PaymentReference"
      PAYMENT_TERMS_NOTE = "ram:SpecifiedTradePaymentTerms/ram:Description"
      PAYMENT_TERMS_DUE_DATE = "ram:SpecifiedTradePaymentTerms/ram:DueDateDateTime/udt:DateTimeString"
      PAYMENT_TERMS_MANDATE = "ram:SpecifiedTradePaymentTerms/ram:DirectDebitMandateID"

      # TaxTotal (BG-23)
      TAX_SUBTOTAL = "ram:ApplicableTradeTax"
      TAX_FALLBACK_CURRENCY = "ram:InvoiceCurrencyCode"
      TAX_CURRENCY = "ram:TaxCurrencyCode"
      TAX = {
        taxable_amount:        "ram:BasisAmount",
        tax_amount:            "ram:CalculatedAmount",
        category_code:         "ram:CategoryCode",
        percent:               "ram:RateApplicablePercent",
        exemption_reason:      "ram:ExemptionReason",
        exemption_reason_code: "ram:ExemptionReasonCode",
      }.freeze

      # LegalMonetaryTotal (BG-22)
      MONETARY_TOTAL = "ram:SpecifiedTradeSettlementHeaderMonetarySummation"
      TOTALS = {
        line_extension_amount:  "ram:LineTotalAmount",
        tax_exclusive_amount:   "ram:TaxBasisTotalAmount",
        tax_inclusive_amount:    "ram:GrandTotalAmount",
        prepaid_amount:          "ram:TotalPrepaidAmount",
        payable_rounding_amount: "ram:RoundingAmount",
        payable_amount:          "ram:DuePayableAmount",
        # Up to two: BT-110 in the invoice currency, BT-111 in BT-6
        tax_total_amount:        "ram:TaxTotalAmount",
        allowance_total_amount:  "ram:AllowanceTotalAmount",
        charge_total_amount:     "ram:ChargeTotalAmount",
      }.freeze

      # AllowanceCharge (BG-20 / BG-21)
      ALLOWANCE_CHARGE = "ram:SpecifiedTradeAllowanceCharge"
      ALLOWANCE_CHARGE_FIELDS = {
        charge_indicator: "ram:ChargeIndicator/udt:Indicator",
        reason:           "ram:Reason",
        reason_code:      "ram:ReasonCode",
        amount:           "ram:ActualAmount",
        base_amount:      "ram:BasisAmount",
        multiplier_factor: "ram:CalculationPercent",
        tax_category_code: "ram:CategoryTradeTax/ram:CategoryCode",
        tax_percent:       "ram:CategoryTradeTax/ram:RateApplicablePercent",
      }.freeze

      # InvoiceLine (BG-25)
      INVOICE_LINE = "#{TRANSACTION}/ram:IncludedSupplyChainTradeLineItem"
      LINE = {
        id:                    "ram:AssociatedDocumentLineDocument/ram:LineID",
        note:                  "ram:AssociatedDocumentLineDocument/ram:IncludedNote/ram:Content",
        invoiced_quantity:     "ram:SpecifiedLineTradeDelivery/ram:BilledQuantity",
        unit_code:             "ram:SpecifiedLineTradeDelivery/ram:BilledQuantity/@unitCode",
        line_extension_amount: "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount",
      }.freeze

      # Invoice line object identifier (BT-128) with scheme (BT-128-1) as
      # additional referenced document with type code 130
      LINE_OBJECT_IDENTIFIER_TYPE_CODE = "130"
      LINE_OBJECT_IDENTIFIER =
        "ram:SpecifiedLineTradeSettlement/ram:AdditionalReferencedDocument" \
        "[ram:TypeCode='#{LINE_OBJECT_IDENTIFIER_TYPE_CODE}']"
      LINE_OBJECT_IDENTIFIER_FIELDS = {
        id:     "ram:IssuerAssignedID",
        scheme: "ram:ReferenceTypeCode",
      }.freeze

      # Invoice line period (BG-26)
      LINE_PERIOD = "ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod"
      LINE_PERIOD_FIELDS = {
        start_date: "ram:StartDateTime/udt:DateTimeString",
        end_date:   "ram:EndDateTime/udt:DateTimeString",
      }.freeze

      # Allowances (BG-27) and charges (BG-28) of the line, fields as in
      # ALLOWANCE_CHARGE_FIELDS. ram:AppliedTradeAllowanceCharge at the gross
      # price is the item price discount (BT-147)
      LINE_ALLOWANCE_CHARGE = "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge"

      # Item (BG-31)
      ITEM = "ram:SpecifiedTradeProduct"
      ITEM_FIELDS = {
        name:               "ram:Name",
        description:        "ram:Description",
        sellers_identifier: "ram:SellerAssignedID",
      }.freeze

      # Item tax (from line settlement, not from product)
      ITEM_TAX = "ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax"
      ITEM_TAX_FIELDS = {
        tax_category: "ram:CategoryCode",
        tax_percent:  "ram:RateApplicablePercent",
      }.freeze

      # Price (BG-29)
      PRICE = "ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice"
      PRICE_FIELDS = {
        amount:                 "ram:ChargeAmount",
        base_quantity:          "ram:BasisQuantity",
        base_quantity_unit_code: "ram:BasisQuantity/@unitCode",
      }.freeze

      # Gross price; the reader takes only the base quantity (BT-149, BT-150)
      # from it, with PRICE_FIELDS
      GROSS_PRICE = "ram:SpecifiedLineTradeAgreement/ram:GrossPriceProductTradePrice"
    end
  end
end
