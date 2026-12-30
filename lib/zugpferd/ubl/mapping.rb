module Zugpferd
  module UBL
    module Mapping
      NS = {
        "ubl" => "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2",
        "cac" => "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
        "cbc" => "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
      }.freeze

      CN_NS = {
        "cn" => "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
        "cac" => "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
        "cbc" => "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
      }.freeze

      # Invoice (BG-0)
      # The elements with a value the binding fixes, which hold no business
      # term: the UBL version (UBL-CR-002), the tax scheme, the type codes
      # that tell the document references apart (UBL-SR-43), and the charge
      # indicator of a price discount. Another value there is content
      FIXED_VALUES = "//cac:TaxScheme/cbc:ID | //cbc:UBLVersionID[.='2.1'] | " \
        "//cac:AdditionalDocumentReference/cbc:DocumentTypeCode[.='50' or .='130'] | " \
        "//cac:DocumentReference/cbc:DocumentTypeCode[.='130'] | " \
        "//cac:Price/cac:AllowanceCharge/cbc:ChargeIndicator[normalize-space()='false' or normalize-space()='0']"

      INVOICE = {
        number: "cbc:ID",
        issue_date: "cbc:IssueDate",
        due_date: "cbc:DueDate",
        type_code: "cbc:InvoiceTypeCode",
        currency_code: "cbc:DocumentCurrencyCode",
        tax_currency_code: "cbc:TaxCurrencyCode",
        buyer_reference: "cbc:BuyerReference",
        buyer_accounting_reference: "cbc:AccountingCost",
        customization_id: "cbc:CustomizationID",
        profile_id: "cbc:ProfileID",
        tax_point_date: "cbc:TaxPointDate"
      }.freeze

      # Invoice note (BG-1). UBL has no element for the subject code (BT-21):
      # it is written as three letters between two "#" at the start of the
      # note, "#AAI#text", which BR-CL-08 of the CEN Schematron reads
      NOTE = "cbc:Note"
      NOTE_SUBJECT_CODE = /\A#([^#]{3})#/

      # BT-9 in a credit note (it has no cbc:DueDate)
      CREDIT_NOTE_DUE_DATE = "cac:PaymentMeans/cbc:PaymentDueDate"

      # Delivery (BG-13)
      DELIVERY = "cac:Delivery"
      DELIVERY_DATE = "cbc:ActualDeliveryDate"
      # Deliver to address (BG-15), fields as in ADDRESS
      DELIVER_TO_ADDRESS = "cac:DeliveryLocation/cac:Address"
      # Deliver to location identifier (BT-71) with its scheme (BT-71-1)
      DELIVER_TO_LOCATION = "cac:DeliveryLocation/cbc:ID"
      # Deliver to party name (BT-70)
      DELIVER_TO_PARTY_NAME = "cac:DeliveryParty/cac:PartyName/cbc:Name"

      # Invoicing period (BG-14). Its cbc:DescriptionCode is the VAT point
      # date code (BT-8), a term of the document; BR-CO-19 of the UBL
      # Schematron passes a cac:InvoicePeriod that has only that code
      INVOICE_PERIOD = "cac:InvoicePeriod"
      INVOICE_PERIOD_FIELDS = {
        start_date: "cbc:StartDate",
        end_date: "cbc:EndDate"
      }.freeze
      TAX_POINT_DATE_CODE = "#{INVOICE_PERIOD}/cbc:DescriptionCode"

      # Project reference (BT-11). CreditNote-2 has no cac:ProjectReference,
      # credit notes carry it as additional document reference with type code 50
      PROJECT_REFERENCE = "cac:ProjectReference/cbc:ID"
      PROJECT_REFERENCE_TYPE_CODE = "50"
      CREDIT_NOTE_PROJECT_REFERENCE =
        "cac:AdditionalDocumentReference[cbc:DocumentTypeCode='#{PROJECT_REFERENCE_TYPE_CODE}']/cbc:ID"
      # Contract reference (BT-12)
      CONTRACT_REFERENCE = "cac:ContractDocumentReference/cbc:ID"
      # Purchase order reference (BT-13)
      ORDER_REFERENCE = "cac:OrderReference/cbc:ID"
      # Written as BT-13 when only BT-14 is set, because cbc:ID is mandatory
      ORDER_REFERENCE_NOT_APPLICABLE = "NA"
      # Sales order reference (BT-14)
      SALES_ORDER_REFERENCE = "cac:OrderReference/cbc:SalesOrderID"
      # Receiving advice reference (BT-15)
      RECEIVING_ADVICE_REFERENCE = "cac:ReceiptDocumentReference/cbc:ID"
      # Despatch advice reference (BT-16)
      DESPATCH_ADVICE_REFERENCE = "cac:DespatchDocumentReference/cbc:ID"
      # Tender or lot reference (BT-17)
      TENDER_OR_LOT_REFERENCE = "cac:OriginatorDocumentReference/cbc:ID"
      # Invoiced object identifier (BT-18) with its scheme (BT-18-1), as
      # additional document reference with type code 130
      INVOICED_OBJECT_IDENTIFIER_TYPE_CODE = "130"
      INVOICED_OBJECT_IDENTIFIER =
        "cac:AdditionalDocumentReference[cbc:DocumentTypeCode='#{INVOICED_OBJECT_IDENTIFIER_TYPE_CODE}']/cbc:ID"

      # Preceding invoice reference (BG-3)
      PRECEDING_INVOICE = "cac:BillingReference/cac:InvoiceDocumentReference"
      PRECEDING_INVOICE_FIELDS = {
        number: "cbc:ID",
        issue_date: "cbc:IssueDate"
      }.freeze

      # Additional supporting documents (BG-24); excludes credit note project
      # references (type code 50) and invoiced object identifiers (type code 130)
      ADDITIONAL_DOCUMENT =
        "cac:AdditionalDocumentReference[not(cbc:DocumentTypeCode='#{PROJECT_REFERENCE_TYPE_CODE}') " \
        "and not(cbc:DocumentTypeCode='#{INVOICED_OBJECT_IDENTIFIER_TYPE_CODE}')]"
      ADDITIONAL_DOCUMENT_FIELDS = {
        id: "cbc:ID",
        description: "cbc:DocumentDescription",
        external_uri: "cac:Attachment/cac:ExternalReference/cbc:URI",
        content: "cac:Attachment/cbc:EmbeddedDocumentBinaryObject"
      }.freeze

      # Seller (BG-4)
      SELLER = "cac:AccountingSupplierParty/cac:Party"
      # Buyer (BG-7)
      BUYER = "cac:AccountingCustomerParty/cac:Party"

      # Payee (BG-10)
      PAYEE = "cac:PayeeParty"
      # Seller tax representative party (BG-11); its postal address (BG-12)
      # has the fields of ADDRESS
      TAX_REPRESENTATIVE = "cac:TaxRepresentativeParty"

      # The bank assigned creditor identifier (BT-90) is a party identifier
      # with the scheme SEPA, of the seller or of the payee: BR-CL-10 of the
      # UBL Schematron allows SEPA under either, UBL-SR-29 once per document
      CREDITOR_REFERENCE_SCHEME = "SEPA"
      CREDITOR_REFERENCE = "cac:PartyIdentification/cbc:ID[@schemeID='#{CREDITOR_REFERENCE_SCHEME}']"

      PARTY = {
        name: "cac:PartyLegalEntity/cbc:RegistrationName",
        trading_name: "cac:PartyName/cbc:Name",
        identifiers: "cac:PartyIdentification/cbc:ID",
        # Without the creditor identifier (BT-90), for the seller (BT-29) and the payee (BT-60)
        seller_identifiers: "cac:PartyIdentification/cbc:ID[not(@schemeID='#{CREDITOR_REFERENCE_SCHEME}')]",
        # The name of the payee (BT-59) and of the tax representative (BT-62);
        # for seller and buyer cac:PartyName is the trading name
        party_name: "cac:PartyName/cbc:Name",
        legal_registration_id: "cac:PartyLegalEntity/cbc:CompanyID",
        legal_form: "cac:PartyLegalEntity/cbc:CompanyLegalForm",
        vat_identifier: "cac:PartyTaxScheme[cac:TaxScheme/cbc:ID='VAT']/cbc:CompanyID",
        tax_registration_identifier: "cac:PartyTaxScheme[cac:TaxScheme/cbc:ID!='VAT']/cbc:CompanyID",
        electronic_address: "cbc:EndpointID"
      }.freeze

      # Postal address (BG-5 / BG-8)
      POSTAL_ADDRESS = "cac:PostalAddress"
      ADDRESS = {
        street_name: "cbc:StreetName",
        additional_street_name: "cbc:AdditionalStreetName",
        address_line_3: "cac:AddressLine/cbc:Line",
        city_name: "cbc:CityName",
        postal_zone: "cbc:PostalZone",
        country_subdivision: "cbc:CountrySubentity",
        country_code: "cac:Country/cbc:IdentificationCode"
      }.freeze

      # Seller contact (BG-6) and buyer contact (BG-9)
      CONTACT = "cac:Contact"
      CONTACT_FIELDS = {
        name: "cbc:Name",
        telephone: "cbc:Telephone",
        email: "cbc:ElectronicMail"
      }.freeze

      # Payment instructions (BG-16). Each credit transfer (BG-17) is a
      # cac:PaymentMeans of its own, as cac:PayeeFinancialAccount is 0..1 in
      # one. The rest of BG-16 is there once: UBL-SR-47 allows one distinct
      # payment means code, UBL-SR-46 one payment means text (BT-82),
      # UBL-SR-44 one distinct remittance information (BT-83), UBL-SR-45 one
      # due date, UBL-SR-54 one card (BG-18) and UBL-SR-55 one mandate (BG-19).
      # The fields of PAYMENT are read from any cac:PaymentMeans, the first
      # one that has them
      PAYMENT_MEANS = "cac:PaymentMeans"
      PAYMENT = {
        payment_means_code: "cbc:PaymentMeansCode",
        payment_means_text: "cbc:PaymentMeansCode/@name",
        payment_id: "cbc:PaymentID"
      }.freeze
      # Payment card information (BG-18), relative to its cac:PaymentMeans.
      # cbc:NetworkID is no term of EN 16931, and mandatory in the XSD
      PAYMENT_CARD = "cac:CardAccount"
      PAYMENT_CARD_FIELDS = {
        account_id: "cbc:PrimaryAccountNumberID",
        network_id: "cbc:NetworkID",
        holder_name: "cbc:HolderName"
      }.freeze
      # Direct debit (BG-19) but the creditor identifier (BT-90), which is
      # CREDITOR_REFERENCE; relative to its cac:PaymentMeans
      DIRECT_DEBIT = "cac:PaymentMandate"
      DIRECT_DEBIT_FIELDS = {
        mandate_reference: "cbc:ID",
        debited_account_id: "cac:PayerFinancialAccount/cbc:ID"
      }.freeze
      # Credit transfer (BG-17), relative to its cac:PaymentMeans
      CREDIT_TRANSFER = "cac:PayeeFinancialAccount"
      CREDIT_TRANSFER_FIELDS = {
        account_id: "cbc:ID",
        account_name: "cbc:Name",
        payment_service_provider_id: "cac:FinancialInstitutionBranch/cbc:ID"
      }.freeze
      PAYMENT_TERMS_NOTE = "cac:PaymentTerms/cbc:Note"

      # TaxTotal (BG-23)
      # Up to two: BT-110 in the document currency with the breakdown, and
      # BT-111 in the VAT accounting currency (BT-6) without it
      TAX_TOTAL = "cac:TaxTotal"
      TAX_TOTAL_AMOUNT = "cbc:TaxAmount"
      TAX_SUBTOTAL = "cac:TaxSubtotal"
      TAX = {
        taxable_amount: "cbc:TaxableAmount",
        tax_amount: "cbc:TaxAmount",
        category_code: "cac:TaxCategory/cbc:ID",
        percent: "cac:TaxCategory/cbc:Percent",
        exemption_reason: "cac:TaxCategory/cbc:TaxExemptionReason",
        exemption_reason_code: "cac:TaxCategory/cbc:TaxExemptionReasonCode"
      }.freeze

      # LegalMonetaryTotal (BG-22)
      MONETARY_TOTAL = "cac:LegalMonetaryTotal"
      TOTALS = {
        line_extension_amount: "cbc:LineExtensionAmount",
        tax_exclusive_amount: "cbc:TaxExclusiveAmount",
        tax_inclusive_amount: "cbc:TaxInclusiveAmount",
        prepaid_amount: "cbc:PrepaidAmount",
        payable_rounding_amount: "cbc:PayableRoundingAmount",
        allowance_total_amount: "cbc:AllowanceTotalAmount",
        charge_total_amount: "cbc:ChargeTotalAmount",
        payable_amount: "cbc:PayableAmount"
      }.freeze

      # AllowanceCharge (BG-20 / BG-21)
      ALLOWANCE_CHARGE = "cac:AllowanceCharge"
      ALLOWANCE_CHARGE_FIELDS = {
        charge_indicator: "cbc:ChargeIndicator",
        reason: "cbc:AllowanceChargeReason",
        reason_code: "cbc:AllowanceChargeReasonCode",
        amount: "cbc:Amount",
        base_amount: "cbc:BaseAmount",
        multiplier_factor: "cbc:MultiplierFactorNumeric",
        tax_category_code: "cac:TaxCategory/cbc:ID",
        tax_percent: "cac:TaxCategory/cbc:Percent"
      }.freeze

      # InvoiceLine (BG-25)
      INVOICE_LINE = "cac:InvoiceLine"
      LINE = {
        id: "cbc:ID",
        invoiced_quantity: "cbc:InvoicedQuantity",
        unit_code: "cbc:InvoicedQuantity/@unitCode",
        line_extension_amount: "cbc:LineExtensionAmount",
        note: "cbc:Note",
        buyer_accounting_reference: "cbc:AccountingCost",
        purchase_order_line_reference: "cac:OrderLineReference/cbc:LineID"
      }.freeze

      # Invoice line object identifier (BT-128) with scheme (BT-128-1) as
      # document reference with type code 130
      LINE_OBJECT_IDENTIFIER_TYPE_CODE = "130"
      LINE_OBJECT_IDENTIFIER =
        "cac:DocumentReference[cbc:DocumentTypeCode='#{LINE_OBJECT_IDENTIFIER_TYPE_CODE}']/cbc:ID"

      # Invoice line period (BG-26)
      LINE_PERIOD = "cac:InvoicePeriod"
      LINE_PERIOD_FIELDS = {
        start_date: "cbc:StartDate",
        end_date: "cbc:EndDate"
      }.freeze

      # Allowances (BG-27) and charges (BG-28) of the line, fields as in
      # ALLOWANCE_CHARGE_FIELDS. The one below cac:Price is the item price
      # discount (BT-147)
      LINE_ALLOWANCE_CHARGE = "cac:AllowanceCharge"

      # Item (BG-31)
      ITEM = "cac:Item"
      ITEM_FIELDS = {
        name: "cbc:Name",
        description: "cbc:Description",
        sellers_identifier: "cac:SellersItemIdentification/cbc:ID",
        buyers_identifier: "cac:BuyersItemIdentification/cbc:ID",
        standard_identifier: "cac:StandardItemIdentification/cbc:ID",
        classifications: "cac:CommodityClassification/cbc:ItemClassificationCode",
        origin_country_code: "cac:OriginCountry/cbc:IdentificationCode",
        tax_category: "cac:ClassifiedTaxCategory/cbc:ID",
        tax_percent: "cac:ClassifiedTaxCategory/cbc:Percent"
      }.freeze

      # Item attributes (BG-32)
      ITEM_ATTRIBUTE = "cac:AdditionalItemProperty"
      ITEM_ATTRIBUTE_FIELDS = {
        name: "cbc:Name",
        value: "cbc:Value"
      }.freeze

      # Price (BG-29)
      PRICE = "cac:Price"
      PRICE_FIELDS = {
        amount: "cbc:PriceAmount",
        base_quantity: "cbc:BaseQuantity",
        base_quantity_unit_code: "cbc:BaseQuantity/@unitCode"
      }.freeze

      # The item price discount (BT-147) and the gross price (BT-148), in one
      # allowance below the price. A charge there is no term of EN 16931
      # (Peppol R044 refuses it), so only an allowance is read
      PRICE_DISCOUNT = "cac:AllowanceCharge[normalize-space(cbc:ChargeIndicator)='false' " \
                       "or normalize-space(cbc:ChargeIndicator)='0']"
      PRICE_DISCOUNT_FIELDS = {
        discount_amount: "cbc:Amount",
        gross_amount: "cbc:BaseAmount"
      }.freeze
    end
  end
end
