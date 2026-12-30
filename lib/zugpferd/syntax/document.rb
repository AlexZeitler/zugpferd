module Zugpferd
  # The syntax layer: what reading and writing share. It holds facts of
  # UBL and CII only, where a business term goes and in which order, and no
  # policy: it does not check a value, round an amount or refuse a code.
  #
  # Why it exists: reading needs a model that keeps whatever a document
  # holds, writing one that holds only what is valid. Passing the writers a
  # {Model}, which readers fill, made them defend themselves against it
  # (strict mode). Here each path hands the serializers what it has decided
  # to write: {Outgoing} what it checked, a converter what it read.
  #
  # The values below are that input. Every member is required, also when it
  # is nil or empty, so that an adapter that forgets a business term raises
  # ArgumentError and does not write less without notice. They mirror what
  # the serializers write, not EN 16931 as a whole.
  module Syntax
    # An identifier with its scheme (e.g. BT-29 with BT-29-1) and the
    # version of the scheme where EN 16931 has one (BT-158-2)
    Identifier = Data.define(:value, :scheme, :scheme_version)

    # A postal address (BG-5, BG-8, BG-12, BG-15); the country code is
    # BT-40, BT-55, BT-69 or BT-80
    Address = Data.define(:street_name, :additional_street_name, :address_line_3, :city_name,
      :postal_zone, :country_subdivision, :country_code)

    # A contact (BG-6, BG-9)
    Contact = Data.define(:name, :telephone, :email)

    # An invoice note (BG-1): BT-22 and BT-21
    Note = Data.define(:content, :subject_code)

    # The seller (BG-4)
    Seller = Data.define(:name, :trading_name, :identifiers, :legal_registration_id, :vat_identifier,
      :tax_registration_identifier, :legal_form, :electronic_address, :postal_address, :contact)

    # The buyer (BG-7)
    Buyer = Data.define(:name, :trading_name, :identifier, :legal_registration_id, :vat_identifier,
      :electronic_address, :postal_address, :contact)

    # The payee (BG-10)
    Payee = Data.define(:name, :identifier, :legal_registration_id)

    # The seller tax representative (BG-11)
    SellerTaxRepresentative = Data.define(:name, :vat_identifier, :postal_address)

    # A period: the invoicing period (BG-14)
    Period = Data.define(:start_date, :end_date)

    # The delivery information (BG-13) with the invoicing period (BG-14)
    # and the deliver to address (BG-15)
    Delivery = Data.define(:actual_delivery_date, :location_identifier, :party_name, :deliver_to_address,
      :invoicing_period)

    # A preceding invoice reference (BG-3)
    PrecedingInvoice = Data.define(:number, :issue_date)

    # An additional supporting document (BG-24)
    AdditionalDocument = Data.define(:id, :description, :external_uri, :content, :mime_code, :filename)

    # A credit transfer (BG-17)
    CreditTransfer = Data.define(:account_id, :account_name, :payment_service_provider_id)

    # The payment card information (BG-18)
    PaymentCard = Data.define(:account_id, :holder_name, :network_id)

    # The direct debit (BG-19)
    DirectDebit = Data.define(:mandate_reference, :creditor_reference_id, :debited_account_id)

    # The payment instructions (BG-16)
    PaymentInstructions = Data.define(:payment_means_code, :payment_means_text, :payment_id,
      :credit_transfers, :payment_card, :direct_debit)

    # A document level allowance (BG-20) or charge (BG-21). The currency is
    # the one a reader found at the amount, else nil for the invoice currency
    AllowanceCharge = Data.define(:charge_indicator, :amount, :base_amount, :multiplier_factor, :reason,
      :reason_code, :tax_category_code, :tax_percent, :currency_code)

    # A line allowance (BG-27) or charge (BG-28)
    LineAllowanceCharge = Data.define(:charge_indicator, :amount, :base_amount, :multiplier_factor, :reason,
      :reason_code)

    # A VAT breakdown entry (BG-23). The currency is the one a reader found
    # at the amounts, else nil for the invoice currency
    TaxSubtotal = Data.define(:taxable_amount, :tax_amount, :category_code, :percent, :exemption_reason,
      :exemption_reason_code, :currency_code)

    # The VAT totals: BT-110 with the VAT breakdown, and BT-111
    TaxBreakdown = Data.define(:tax_amount, :tax_amount_in_tax_currency, :currency_code, :subtotals)

    # The document totals (BG-22)
    MonetaryTotals = Data.define(:line_extension_amount, :allowance_total_amount, :charge_total_amount,
      :tax_exclusive_amount, :tax_inclusive_amount, :prepaid_amount, :payable_rounding_amount, :payable_amount)

    # An item attribute (BG-32)
    ItemAttribute = Data.define(:name, :value)

    # The item information (BG-31) with the VAT information of the line (BG-30)
    Item = Data.define(:name, :description, :sellers_identifier, :buyers_identifier, :standard_identifier,
      :classifications, :origin_country_code, :tax_category, :tax_percent, :item_attributes)

    # The price details (BG-29)
    Price = Data.define(:amount, :base_quantity, :base_quantity_unit_code, :discount_amount, :gross_amount)

    # An invoice line (BG-25)
    LineItem = Data.define(:id, :note, :invoiced_quantity, :unit_code, :line_extension_amount,
      :buyer_accounting_reference, :period_start_date, :period_end_date, :purchase_order_line_reference,
      :object_identifier, :object_identifier_scheme, :allowance_charges, :item, :price)

    # The document. Whether it is an invoice or a credit note follows from
    # the type code (BT-3), see {Model::DocumentTypes.credit_note?}
    Document = Data.define(:customization_id, :profile_id, :number, :issue_date, :type_code, :currency_code,
      :tax_currency_code, :due_date, :tax_point_date, :tax_point_date_code, :notes, :buyer_reference,
      :buyer_accounting_reference, :purchase_order_reference, :seller_order_reference, :contract_reference,
      :project_reference, :tender_or_lot_reference, :despatch_advice_reference, :receiving_advice_reference,
      :invoiced_object_identifier, :preceding_invoices, :additional_documents, :seller, :buyer, :payee,
      :seller_tax_representative, :delivery, :payment_instructions, :payment_terms, :allowance_charges,
      :tax_breakdown, :monetary_totals, :line_items)
  end
end
