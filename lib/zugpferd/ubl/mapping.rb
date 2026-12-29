module Zugpferd
  module UBL
    module Mapping
      NS = {
        "ubl" => "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2",
        "cac" => "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
        "cbc" => "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
      }.freeze

      CN_NS = {
        "cn" => "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
        "cac" => "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
        "cbc" => "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
      }.freeze

      # Invoice (BG-0)
      INVOICE = {
        number:             "cbc:ID",
        issue_date:         "cbc:IssueDate",
        due_date:           "cbc:DueDate",
        type_code:          "cbc:InvoiceTypeCode",
        currency_code:      "cbc:DocumentCurrencyCode",
        tax_currency_code:  "cbc:TaxCurrencyCode",
        buyer_reference:    "cbc:BuyerReference",
        buyer_accounting_reference: "cbc:AccountingCost",
        customization_id:   "cbc:CustomizationID",
        profile_id:         "cbc:ProfileID",
        note:               "cbc:Note",
      }.freeze

      # BT-9 in a credit note (it has no cbc:DueDate)
      CREDIT_NOTE_DUE_DATE = "cac:PaymentMeans/cbc:PaymentDueDate"

      # Delivery (BG-13)
      DELIVERY = "cac:Delivery"
      DELIVERY_DATE = "cbc:ActualDeliveryDate"
      # Deliver to address (BG-15), fields as in ADDRESS
      DELIVER_TO_ADDRESS = "cac:DeliveryLocation/cac:Address"

      # Invoicing period (BG-14)
      INVOICE_PERIOD = "cac:InvoicePeriod"
      INVOICE_PERIOD_FIELDS = {
        start_date: "cbc:StartDate",
        end_date:   "cbc:EndDate",
      }.freeze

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

      # Preceding invoice reference (BG-3)
      PRECEDING_INVOICE = "cac:BillingReference/cac:InvoiceDocumentReference"
      PRECEDING_INVOICE_FIELDS = {
        number:     "cbc:ID",
        issue_date: "cbc:IssueDate",
      }.freeze

      # Additional supporting documents (BG-24); excludes credit note project
      # references (type code 50) and invoiced object identifiers (type code 130)
      ADDITIONAL_DOCUMENT =
        "cac:AdditionalDocumentReference[not(cbc:DocumentTypeCode='#{PROJECT_REFERENCE_TYPE_CODE}') " \
        "and not(cbc:DocumentTypeCode='130')]"
      ADDITIONAL_DOCUMENT_FIELDS = {
        id:           "cbc:ID",
        description:  "cbc:DocumentDescription",
        external_uri: "cac:Attachment/cac:ExternalReference/cbc:URI",
        content:      "cac:Attachment/cbc:EmbeddedDocumentBinaryObject",
      }.freeze

      # Seller (BG-4)
      SELLER = "cac:AccountingSupplierParty/cac:Party"
      # Buyer (BG-7)
      BUYER = "cac:AccountingCustomerParty/cac:Party"

      CREDITOR_REFERENCE_SCHEME = "SEPA"
      CREDITOR_REFERENCE = "cac:PartyIdentification/cbc:ID[@schemeID='#{CREDITOR_REFERENCE_SCHEME}']"

      PARTY = {
        name:                    "cac:PartyLegalEntity/cbc:RegistrationName",
        trading_name:            "cac:PartyName/cbc:Name",
        identifiers:             "cac:PartyIdentification/cbc:ID",
        seller_identifiers:      "cac:PartyIdentification/cbc:ID[not(@schemeID='#{CREDITOR_REFERENCE_SCHEME}')]",
        legal_registration_id:   "cac:PartyLegalEntity/cbc:CompanyID",
        legal_form:              "cac:PartyLegalEntity/cbc:CompanyLegalForm",
        vat_identifier:          "cac:PartyTaxScheme[cac:TaxScheme/cbc:ID='VAT']/cbc:CompanyID",
        tax_registration_identifier: "cac:PartyTaxScheme[cac:TaxScheme/cbc:ID!='VAT']/cbc:CompanyID",
        electronic_address:      "cbc:EndpointID",
      }.freeze

      # Postal address (BG-5 / BG-8)
      POSTAL_ADDRESS = "cac:PostalAddress"
      ADDRESS = {
        street_name:  "cbc:StreetName",
        additional_street_name: "cbc:AdditionalStreetName",
        address_line_3: "cac:AddressLine/cbc:Line",
        city_name:    "cbc:CityName",
        postal_zone:  "cbc:PostalZone",
        country_subdivision: "cbc:CountrySubentity",
        country_code: "cac:Country/cbc:IdentificationCode",
      }.freeze

      # Seller contact (BG-6) and buyer contact (BG-9)
      CONTACT = "cac:Contact"
      CONTACT_FIELDS = {
        name:      "cbc:Name",
        telephone: "cbc:Telephone",
        email:     "cbc:ElectronicMail",
      }.freeze

      # PaymentMeans (BG-16)
      PAYMENT_MEANS = "cac:PaymentMeans"
      PAYMENT = {
        payment_means_code: "cbc:PaymentMeansCode",
        payment_id:         "cbc:PaymentID",
        account_id:         "cac:PayeeFinancialAccount/cbc:ID",
        account_name:       "cac:PayeeFinancialAccount/cbc:Name",
        payment_service_provider_id: "cac:PayeeFinancialAccount/cac:FinancialInstitutionBranch/cbc:ID",
        card_account_id:    "cac:CardAccount/cbc:PrimaryAccountNumberID",
        card_network_id:    "cac:CardAccount/cbc:NetworkID",
        card_holder_name:   "cac:CardAccount/cbc:HolderName",
        mandate_reference:  "cac:PaymentMandate/cbc:ID",
        debited_account_id: "cac:PaymentMandate/cac:PayerFinancialAccount/cbc:ID",
      }.freeze
      PAYMENT_TERMS_NOTE = "cac:PaymentTerms/cbc:Note"

      # TaxTotal (BG-23)
      # Up to two: BT-110 in the document currency with the breakdown, and
      # BT-111 in the VAT accounting currency (BT-6) without it
      TAX_TOTAL = "cac:TaxTotal"
      TAX_TOTAL_AMOUNT = "cbc:TaxAmount"
      TAX_SUBTOTAL = "cac:TaxSubtotal"
      TAX = {
        taxable_amount:        "cbc:TaxableAmount",
        tax_amount:            "cbc:TaxAmount",
        category_code:         "cac:TaxCategory/cbc:ID",
        percent:               "cac:TaxCategory/cbc:Percent",
        exemption_reason:      "cac:TaxCategory/cbc:TaxExemptionReason",
        exemption_reason_code: "cac:TaxCategory/cbc:TaxExemptionReasonCode",
      }.freeze

      # LegalMonetaryTotal (BG-22)
      MONETARY_TOTAL = "cac:LegalMonetaryTotal"
      TOTALS = {
        line_extension_amount:  "cbc:LineExtensionAmount",
        tax_exclusive_amount:   "cbc:TaxExclusiveAmount",
        tax_inclusive_amount:    "cbc:TaxInclusiveAmount",
        prepaid_amount:          "cbc:PrepaidAmount",
        payable_rounding_amount: "cbc:PayableRoundingAmount",
        allowance_total_amount:  "cbc:AllowanceTotalAmount",
        charge_total_amount:     "cbc:ChargeTotalAmount",
        payable_amount:          "cbc:PayableAmount",
      }.freeze

      # AllowanceCharge (BG-20 / BG-21)
      ALLOWANCE_CHARGE = "cac:AllowanceCharge"
      ALLOWANCE_CHARGE_FIELDS = {
        charge_indicator: "cbc:ChargeIndicator",
        reason:           "cbc:AllowanceChargeReason",
        reason_code:      "cbc:AllowanceChargeReasonCode",
        amount:           "cbc:Amount",
        base_amount:      "cbc:BaseAmount",
        multiplier_factor: "cbc:MultiplierFactorNumeric",
        tax_category_code: "cac:TaxCategory/cbc:ID",
        tax_percent:       "cac:TaxCategory/cbc:Percent",
      }.freeze

      # InvoiceLine (BG-25)
      INVOICE_LINE = "cac:InvoiceLine"
      LINE = {
        id:                    "cbc:ID",
        invoiced_quantity:     "cbc:InvoicedQuantity",
        unit_code:             "cbc:InvoicedQuantity/@unitCode",
        line_extension_amount: "cbc:LineExtensionAmount",
        note:                  "cbc:Note",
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
        end_date:   "cbc:EndDate",
      }.freeze

      # Allowances (BG-27) and charges (BG-28) of the line, fields as in
      # ALLOWANCE_CHARGE_FIELDS. The one below cac:Price is the item price
      # discount (BT-147)
      LINE_ALLOWANCE_CHARGE = "cac:AllowanceCharge"

      # Item (BG-31)
      ITEM = "cac:Item"
      ITEM_FIELDS = {
        name:              "cbc:Name",
        description:       "cbc:Description",
        sellers_identifier: "cac:SellersItemIdentification/cbc:ID",
        tax_category:      "cac:ClassifiedTaxCategory/cbc:ID",
        tax_percent:       "cac:ClassifiedTaxCategory/cbc:Percent",
      }.freeze

      # Price (BG-29)
      PRICE = "cac:Price"
      PRICE_FIELDS = {
        amount:                 "cbc:PriceAmount",
        base_quantity:          "cbc:BaseQuantity",
        base_quantity_unit_code: "cbc:BaseQuantity/@unitCode",
      }.freeze
    end
  end
end
