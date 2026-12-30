module Zugpferd
  module CII
    module Mapping
      NS = {
        "rsm" => "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100",
        "ram" => "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100",
        "udt" => "urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100",
        "qdt" => "urn:un:unece:uncefact:data:standard:QualifiedDataType:100"
      }.freeze

      # The only date format EN 16931 allows in CII: CCYYMMDD
      DATE_FORMAT = "102"

      # Document context
      CONTEXT = "rsm:ExchangedDocumentContext"
      DOCUMENT = "rsm:ExchangedDocument"
      TRANSACTION = "rsm:SupplyChainTradeTransaction"

      # Invoice header (BG-0)
      # The elements with a value the binding fixes, which hold no business
      # term: the tax type, the type codes that tell the referenced documents
      # apart (CII-DT-018), the name of the project, see PROJECT_NAME, and
      # the charge indicator of a price discount (CII-SR-119). Another value
      # there is content
      FIXED_VALUES = "//ram:ApplicableTradeTax/ram:TypeCode[.='VAT'] | //ram:CategoryTradeTax/ram:TypeCode[.='VAT'] | " \
        "//ram:AdditionalReferencedDocument/ram:TypeCode[.='50' or .='130' or .='916'] | " \
        "//ram:SpecifiedProcuringProject/ram:Name[.='Project reference' or .=../ram:ID] | " \
        "//ram:AppliedTradeAllowanceCharge/ram:ChargeIndicator/udt:Indicator[normalize-space()='false' or normalize-space()='0']"

      INVOICE = {
        number: "#{DOCUMENT}/ram:ID",
        issue_date: "#{DOCUMENT}/ram:IssueDateTime/udt:DateTimeString",
        type_code: "#{DOCUMENT}/ram:TypeCode",
        customization_id: "#{CONTEXT}/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID",
        profile_id: "#{CONTEXT}/ram:BusinessProcessSpecifiedDocumentContextParameter/ram:ID"
      }.freeze

      # Invoice notes (BG-1)
      NOTE = "#{DOCUMENT}/ram:IncludedNote"
      NOTE_FIELDS = {
        content: "ram:Content",
        subject_code: "ram:SubjectCode"
      }.freeze

      # Delivery (BG-13), relative to the delivery node
      DELIVERY = "#{TRANSACTION}/ram:ApplicableHeaderTradeDelivery"
      DELIVERY_DATE = "ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime/udt:DateTimeString"
      SHIP_TO = "ram:ShipToTradeParty"
      # Deliver to address (BG-15), fields as in ADDRESS
      DELIVER_TO_ADDRESS = "#{SHIP_TO}/ram:PostalTradeAddress"
      # Deliver to party name (BT-70)
      DELIVER_TO_PARTY_NAME = "#{SHIP_TO}/ram:Name"
      # Deliver to location identifier (BT-71): ram:GlobalID with its scheme
      # (BT-71-1, BR-CL-26), ram:ID without
      DELIVER_TO_LOCATION = "#{SHIP_TO}/ram:ID | #{SHIP_TO}/ram:GlobalID"
      # Receiving advice reference (BT-15)
      RECEIVING_ADVICE_REFERENCE = "ram:ReceivingAdviceReferencedDocument/ram:IssuerAssignedID"
      # Despatch advice reference (BT-16)
      DESPATCH_ADVICE_REFERENCE = "ram:DespatchAdviceReferencedDocument/ram:IssuerAssignedID"

      # Settlement (contains currency, payment, tax, totals)
      SETTLEMENT = "#{TRANSACTION}/ram:ApplicableHeaderTradeSettlement"
      AGREEMENT = "#{TRANSACTION}/ram:ApplicableHeaderTradeAgreement"

      # Invoicing period (BG-14)
      BILLING_PERIOD = "ram:BillingSpecifiedPeriod"
      BILLING_PERIOD_FIELDS = {
        start_date: "ram:StartDateTime/udt:DateTimeString",
        end_date: "ram:EndDateTime/udt:DateTimeString"
      }.freeze

      # Value added tax point date (BT-7) and its code (BT-8), relative to the
      # settlement node. CII has a place at each VAT breakdown entry, EN 16931
      # one value: CII-SR-461 allows one ram:TaxPointDate, CII-SR-462 one
      # distinct ram:DueDateTypeCode
      TAX_POINT_DATE = "ram:ApplicableTradeTax/ram:TaxPointDate/udt:DateString"
      TAX_POINT_DATE_CODE = "ram:ApplicableTradeTax/ram:DueDateTypeCode"
      # BT-8 is a code of UNTDID 2005 in EN 16931 and UBL ("3", "35", "432",
      # BR-CL-06 of the UBL Schematron), and of UNTDID 2475 in CII ("5",
      # "29", "72", BR-CL-06 of the CII Schematron): the invoice date, the
      # delivery date, the payment date. CII code => EN 16931 code
      TAX_POINT_DATE_CODES = {"5" => "3", "29" => "35", "72" => "432"}.freeze

      # Preceding invoice reference (BG-3), relative to the settlement node
      PRECEDING_INVOICE = "ram:InvoiceReferencedDocument"
      PRECEDING_INVOICE_FIELDS = {
        number: "ram:IssuerAssignedID",
        issue_date: "ram:FormattedIssueDateTime/qdt:DateTimeString"
      }.freeze

      # Additional supporting documents (BG-24), relative to the agreement node
      ADDITIONAL_DOCUMENT_TYPE_CODE = "916"
      ADDITIONAL_DOCUMENT = "ram:AdditionalReferencedDocument[ram:TypeCode='#{ADDITIONAL_DOCUMENT_TYPE_CODE}']"
      ADDITIONAL_DOCUMENT_FIELDS = {
        id: "ram:IssuerAssignedID",
        description: "ram:Name",
        external_uri: "ram:URIID",
        content: "ram:AttachmentBinaryObject"
      }.freeze

      # Tender or lot reference (BT-17) and invoiced object identifier (BT-18)
      # with its scheme (BT-18-1): additional referenced documents with their
      # type code, relative to the agreement node
      TENDER_OR_LOT_REFERENCE_TYPE_CODE = "50"
      TENDER_OR_LOT_REFERENCE =
        "ram:AdditionalReferencedDocument[ram:TypeCode='#{TENDER_OR_LOT_REFERENCE_TYPE_CODE}']/ram:IssuerAssignedID"
      INVOICED_OBJECT_IDENTIFIER_TYPE_CODE = "130"
      INVOICED_OBJECT_IDENTIFIER =
        "ram:AdditionalReferencedDocument[ram:TypeCode='#{INVOICED_OBJECT_IDENTIFIER_TYPE_CODE}']"

      INVOICE_SETTLEMENT = {
        currency_code: "#{SETTLEMENT}/ram:InvoiceCurrencyCode",
        tax_currency_code: "#{SETTLEMENT}/ram:TaxCurrencyCode",
        buyer_reference: "#{AGREEMENT}/ram:BuyerReference",
        purchase_order_reference: "#{AGREEMENT}/ram:BuyerOrderReferencedDocument/ram:IssuerAssignedID",
        seller_order_reference: "#{AGREEMENT}/ram:SellerOrderReferencedDocument/ram:IssuerAssignedID",
        contract_reference: "#{AGREEMENT}/ram:ContractReferencedDocument/ram:IssuerAssignedID",
        project_reference: "#{AGREEMENT}/ram:SpecifiedProcuringProject/ram:ID",
        buyer_accounting_reference: "#{SETTLEMENT}/ram:ReceivableSpecifiedTradeAccountingAccount/ram:ID"
      }.freeze

      # Mandatory ram:Name of ram:SpecifiedProcuringProject, no business term in EN 16931
      PROJECT_NAME = "Project reference"

      # Seller (BG-4)
      SELLER = "#{AGREEMENT}/ram:SellerTradeParty"
      # Buyer (BG-7)
      BUYER = "#{AGREEMENT}/ram:BuyerTradeParty"
      # Seller tax representative party (BG-11); its postal address (BG-12)
      # has the fields of ADDRESS
      SELLER_TAX_REPRESENTATIVE = "#{AGREEMENT}/ram:SellerTaxRepresentativeTradeParty"
      # Payee (BG-10), relative to the settlement node. CII-SR-409 forbids it
      # below ram:SpecifiedTradePaymentTerms
      PAYEE = "ram:PayeeTradeParty"

      PARTY = {
        name: "ram:Name",
        trading_name: "ram:SpecifiedLegalOrganization/ram:TradingBusinessName",
        identifiers: "ram:ID | ram:GlobalID",
        legal_registration_id: "ram:SpecifiedLegalOrganization/ram:ID",
        legal_form: "ram:Description",
        vat_identifier: "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='VA']",
        tax_registration_identifier: "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='FC']",
        electronic_address: "ram:URIUniversalCommunication/ram:URIID"
      }.freeze

      # Postal address (BG-5 / BG-8)
      POSTAL_ADDRESS = "ram:PostalTradeAddress"
      ADDRESS = {
        street_name: "ram:LineOne",
        additional_street_name: "ram:LineTwo",
        address_line_3: "ram:LineThree",
        city_name: "ram:CityName",
        postal_zone: "ram:PostcodeCode",
        country_subdivision: "ram:CountrySubDivisionName",
        country_code: "ram:CountryID"
      }.freeze

      # Seller contact (BG-6) and buyer contact (BG-9)
      CONTACT = "ram:DefinedTradeContact"
      CONTACT_FIELDS = {
        # PersonName and DepartmentName both map to BT-41 / BT-56 (CII-SR-465 / CII-SR-466);
        # PersonName comes first in TradeContactType document order.
        name: "ram:PersonName | ram:DepartmentName",
        telephone: "ram:TelephoneUniversalCommunication/ram:CompleteNumber",
        email: "ram:EmailURIUniversalCommunication/ram:URIID"
      }.freeze

      # Payment instructions (BG-16). Each credit transfer (BG-17) is a
      # ram:SpecifiedTradeSettlementPaymentMeans of its own, as its
      # ram:PayeePartyCreditorFinancialAccount is 0..1, with the payment means
      # code of BG-16. The fields of PAYMENT are read from any of them, the
      # first one that has them
      PAYMENT_MEANS = "ram:SpecifiedTradeSettlementPaymentMeans"
      PAYMENT = {
        payment_means_code: "ram:TypeCode",
        payment_means_text: "ram:Information"
      }.freeze
      # Payment card information (BG-18), relative to its payment means
      PAYMENT_CARD = "ram:ApplicableTradeSettlementFinancialCard"
      PAYMENT_CARD_FIELDS = {
        account_id: "ram:ID",
        holder_name: "ram:CardholderName"
      }.freeze
      # Direct debit (BG-19): the debited account (BT-91) relative to its
      # payment means, the creditor identifier (BT-90) and the mandate
      # reference (BT-89) relative to the settlement, see
      # CREDITOR_REFERENCE_ID and PAYMENT_TERMS_MANDATE
      DEBITED_ACCOUNT = "ram:PayerPartyDebtorFinancialAccount/ram:IBANID"
      # Credit transfer (BG-17), relative to its payment means. The
      # account (BT-84) is an IBAN, or any other account; the IBAN comes
      # first where a document has both
      CREDIT_TRANSFER = "ram:PayeePartyCreditorFinancialAccount | ram:PayeeSpecifiedCreditorFinancialInstitution"
      CREDIT_TRANSFER_FIELDS = {
        account_id: "ram:PayeePartyCreditorFinancialAccount/ram:IBANID" \
                    " | ram:PayeePartyCreditorFinancialAccount/ram:ProprietaryID",
        account_name: "ram:PayeePartyCreditorFinancialAccount/ram:AccountName",
        payment_service_provider_id: "ram:PayeeSpecifiedCreditorFinancialInstitution/ram:BICID"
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
        taxable_amount: "ram:BasisAmount",
        tax_amount: "ram:CalculatedAmount",
        category_code: "ram:CategoryCode",
        percent: "ram:RateApplicablePercent",
        exemption_reason: "ram:ExemptionReason",
        exemption_reason_code: "ram:ExemptionReasonCode"
      }.freeze

      # LegalMonetaryTotal (BG-22)
      MONETARY_TOTAL = "ram:SpecifiedTradeSettlementHeaderMonetarySummation"
      TOTALS = {
        line_extension_amount: "ram:LineTotalAmount",
        tax_exclusive_amount: "ram:TaxBasisTotalAmount",
        tax_inclusive_amount: "ram:GrandTotalAmount",
        prepaid_amount: "ram:TotalPrepaidAmount",
        payable_rounding_amount: "ram:RoundingAmount",
        payable_amount: "ram:DuePayableAmount",
        # Up to two: BT-110 in the invoice currency, BT-111 in BT-6
        tax_total_amount: "ram:TaxTotalAmount",
        allowance_total_amount: "ram:AllowanceTotalAmount",
        charge_total_amount: "ram:ChargeTotalAmount"
      }.freeze

      # AllowanceCharge (BG-20 / BG-21)
      ALLOWANCE_CHARGE = "ram:SpecifiedTradeAllowanceCharge"
      ALLOWANCE_CHARGE_FIELDS = {
        charge_indicator: "ram:ChargeIndicator/udt:Indicator",
        reason: "ram:Reason",
        reason_code: "ram:ReasonCode",
        amount: "ram:ActualAmount",
        base_amount: "ram:BasisAmount",
        multiplier_factor: "ram:CalculationPercent",
        tax_category_code: "ram:CategoryTradeTax/ram:CategoryCode",
        tax_percent: "ram:CategoryTradeTax/ram:RateApplicablePercent"
      }.freeze

      # InvoiceLine (BG-25)
      INVOICE_LINE = "#{TRANSACTION}/ram:IncludedSupplyChainTradeLineItem"
      LINE = {
        id: "ram:AssociatedDocumentLineDocument/ram:LineID",
        note: "ram:AssociatedDocumentLineDocument/ram:IncludedNote/ram:Content",
        invoiced_quantity: "ram:SpecifiedLineTradeDelivery/ram:BilledQuantity",
        unit_code: "ram:SpecifiedLineTradeDelivery/ram:BilledQuantity/@unitCode",
        line_extension_amount: "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount",
        purchase_order_line_reference: "ram:SpecifiedLineTradeAgreement/ram:BuyerOrderReferencedDocument/ram:LineID",
        buyer_accounting_reference: "ram:SpecifiedLineTradeSettlement/ram:ReceivableSpecifiedTradeAccountingAccount/ram:ID"
      }.freeze

      # Invoice line object identifier (BT-128) with scheme (BT-128-1) as
      # additional referenced document with type code 130
      LINE_OBJECT_IDENTIFIER_TYPE_CODE = "130"
      LINE_OBJECT_IDENTIFIER =
        "ram:SpecifiedLineTradeSettlement/ram:AdditionalReferencedDocument" \
        "[ram:TypeCode='#{LINE_OBJECT_IDENTIFIER_TYPE_CODE}']"
      LINE_OBJECT_IDENTIFIER_FIELDS = {
        id: "ram:IssuerAssignedID",
        scheme: "ram:ReferenceTypeCode"
      }.freeze

      # Invoice line period (BG-26)
      LINE_PERIOD = "ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod"
      LINE_PERIOD_FIELDS = {
        start_date: "ram:StartDateTime/udt:DateTimeString",
        end_date: "ram:EndDateTime/udt:DateTimeString"
      }.freeze

      # Allowances (BG-27) and charges (BG-28) of the line, fields as in
      # ALLOWANCE_CHARGE_FIELDS. ram:AppliedTradeAllowanceCharge at the gross
      # price is the item price discount (BT-147)
      LINE_ALLOWANCE_CHARGE = "ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge"

      # Item (BG-31)
      ITEM = "ram:SpecifiedTradeProduct"
      ITEM_FIELDS = {
        name: "ram:Name",
        description: "ram:Description",
        sellers_identifier: "ram:SellerAssignedID",
        buyers_identifier: "ram:BuyerAssignedID",
        standard_identifier: "ram:GlobalID",
        classifications: "ram:DesignatedProductClassification/ram:ClassCode",
        origin_country_code: "ram:OriginTradeCountry/ram:ID"
      }.freeze

      # Item attributes (BG-32)
      ITEM_ATTRIBUTE = "ram:ApplicableProductCharacteristic"
      ITEM_ATTRIBUTE_FIELDS = {
        name: "ram:Description",
        value: "ram:Value"
      }.freeze

      # Item tax (from line settlement, not from product)
      ITEM_TAX = "ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax"
      ITEM_TAX_FIELDS = {
        tax_category: "ram:CategoryCode",
        tax_percent: "ram:RateApplicablePercent"
      }.freeze

      # Price (BG-29)
      PRICE = "ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice"
      PRICE_FIELDS = {
        amount: "ram:ChargeAmount",
        base_quantity: "ram:BasisQuantity",
        base_quantity_unit_code: "ram:BasisQuantity/@unitCode"
      }.freeze

      # Gross price (BT-148) with the item price discount (BT-147). The base
      # quantity (BT-149, BT-150) is read from it as well, with PRICE_FIELDS.
      # A charge there is no term of EN 16931 (Peppol R044 refuses it), so
      # only an allowance is read
      GROSS_PRICE = "ram:SpecifiedLineTradeAgreement/ram:GrossPriceProductTradePrice"
      GROSS_PRICE_FIELDS = {
        gross_amount: "ram:ChargeAmount",
        discount_amount: "ram:AppliedTradeAllowanceCharge" \
                         "[normalize-space(ram:ChargeIndicator/udt:Indicator)='false' " \
                         "or normalize-space(ram:ChargeIndicator/udt:Indicator)='0']/ram:ActualAmount"
      }.freeze
    end
  end
end
