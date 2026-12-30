# For each code the writers write, a change to the sample invoice that
# puts a code outside its code list there, by the business term of the
# code. The strict writers and Zugpferd::Conversion::Check must find each.
module CodeMutations
  include Zugpferd::Model

  # @return [Hash{String => Proc}] business term => change of a sample invoice
  def code_mutations
    {
      "BT-3" => ->(i) { i.type_code = "999" },
      "BT-5" => ->(i) { i.currency_code = "EURO" },
      "BT-6" => ->(i) { i.tax_currency_code = "EURO" },
      "BT-8" => ->(i) { i.tax_point_date_code = "XX" },
      "BT-18-1" => ->(i) { i.invoiced_object_identifier = Identifier.new(value: "OK-1", scheme: "XX") },
      "BT-21" => ->(i) { i.notes << InvoiceNote.new(content: "x", subject_code: "XYZ") },
      "BT-29-1" => ->(i) { i.seller.identifiers << Identifier.new(value: "4000001123452", scheme: "GLN") },
      "BT-30-1" => ->(i) { i.seller.legal_registration_id = Identifier.new(value: "HRB 1", scheme: "HRB") },
      "BT-34-1" => ->(i) { i.seller.electronic_address.scheme = "EMAIL" },
      "BT-40" => ->(i) { i.seller.postal_address.country_code = "Germany" },
      "BT-46-1" => ->(i) { i.buyer.identifier = Identifier.new(value: "4000001123452", scheme: "GLN") },
      "BT-47-1" => ->(i) { i.buyer.legal_registration_id = Identifier.new(value: "HRB 1", scheme: "HRB") },
      "BT-49-1" => ->(i) { i.buyer.electronic_address.scheme = "EMAIL" },
      "BT-55" => ->(i) { i.buyer.postal_address.country_code = "XX" },
      "BT-60-1" => ->(i) { i.payee = Payee.new(name: "x", identifier: Identifier.new(value: "1", scheme: "GLN")) },
      "BT-61-1" => ->(i) { i.payee = Payee.new(name: "x", legal_registration_id: Identifier.new(value: "1", scheme: "HRB")) },
      "BT-69" => ->(i) {
        i.seller_tax_representative = SellerTaxRepresentative.new(name: "x", vat_identifier: "DE1",
          postal_address: SellerTaxRepresentativeAddress.new(country_code: "Germany"))
      },
      "BT-71-1" => ->(i) { i.delivery = Delivery.new(location_identifier: Identifier.new(value: "68", scheme: "GLN")) },
      "BT-80" => ->(i) { i.delivery = Delivery.new(deliver_to_address: DeliverToAddress.new(country_code: "D")) },
      "BT-81" => ->(i) { i.payment_instructions.payment_means_code = "SEPA" },
      "BT-95" => ->(i) { i.allowance_charges << allowance_charge(false, tax_category_code: "X") },
      "BT-98" => ->(i) { i.allowance_charges << allowance_charge(false, reason_code: "FC") },
      "BT-102" => ->(i) { i.allowance_charges << allowance_charge(true, tax_category_code: "X") },
      "BT-105" => ->(i) { i.allowance_charges << allowance_charge(true, reason_code: "999") },
      "BT-118" => ->(i) { i.tax_breakdown.subtotals.first.category_code = "X" },
      "BT-110" => ->(i) { i.tax_breakdown.currency_code = "EURO" },
      "BT-121" => ->(i) { i.tax_breakdown.subtotals.first.exemption_reason_code = "VATEX-DE-1" },
      "BT-125-1" => ->(i) { i.additional_documents << attachment("application/zip") },
      "BT-128-1" => ->(i) { i.line_items.first.object_identifier_scheme = "XX" },
      "BT-140" => ->(i) { i.line_items.first.allowance_charges << line_allowance_charge(false, reason_code: "FC") },
      "BT-145" => ->(i) { i.line_items.first.allowance_charges << line_allowance_charge(true, reason_code: "95") },
      "BT-150" => ->(i) {
        i.line_items.first.price.base_quantity = 1
        i.line_items.first.price.base_quantity_unit_code = "Stk"
      },
      "BT-151" => ->(i) { i.line_items.first.item.tax_category = "X" },
      "BT-157-1" => ->(i) { i.line_items.first.item.standard_identifier = Identifier.new(value: "1", scheme: "GTIN") },
      "BT-158-1" => ->(i) { i.line_items.first.item.classifications << Identifier.new(value: "1", scheme: "CPV") },
      "BT-159" => ->(i) { i.line_items.first.item.origin_country_code = "Germany" }
    }
  end

  private

  def allowance_charge(charge, **attributes)
    AllowanceCharge.new(charge_indicator: charge, amount: 1, tax_category_code: "S", tax_percent: 19, **attributes)
  end

  def line_allowance_charge(charge, **attributes)
    LineAllowanceCharge.new(charge_indicator: charge, amount: 1, **attributes)
  end

  def attachment(mime_code)
    AdditionalDocument.new(id: "A-1", content: "data", mime_code: mime_code, filename: "a.bin")
  end
end
