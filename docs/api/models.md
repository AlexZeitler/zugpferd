---
outline: deep
---

# Data Model

All model classes live under `Zugpferd::Model` and map to EN 16931 Business Groups (BGs) and Business Terms (BTs) as used by XRechnung and ZUGFeRD. Monetary values are `BigDecimal`, dates are `Date` objects.

## BillingDocument Module

All document types include the `BillingDocument` module which provides the shared attributes and initialization logic. Each class defines a `TYPE_CODE` constant that serves as the default for `type_code`.

| Class | TYPE_CODE | Description |
|-------|-----------|-------------|
| `Model::Invoice` | `"380"` | Commercial Invoice |
| `Model::CreditNote` | `"381"` | Credit Note |
| `Model::CorrectedInvoice` | `"384"` | Corrected Invoice |
| `Model::SelfBilledInvoice` | `"389"` | Self-billed Invoice |
| `Model::PartialInvoice` | `"326"` | Partial Invoice |
| `Model::PrepaymentInvoice` | `"386"` | Prepayment Invoice |

## Invoice (BG-0)

Commercial Invoice, type code 380.

```ruby
invoice = Zugpferd::Model::Invoice.new(
  number: "INV-001",       # BT-1 (required)
  issue_date: Date.today,  # BT-2 (required)
  currency_code: "EUR"     # BT-5 (default: "EUR")
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `number` | BT-1 | `String` | Invoice number |
| `issue_date` | BT-2 | `Date` | Issue date |
| `due_date` | BT-9 | `Date` | Payment due date |
| `type_code` | BT-3 | `String` | Invoice type code (see [supported types](#supported-type-codes)) |
| `currency_code` | BT-5 | `String` | Document currency |
| `tax_currency_code` | BT-6 | `String` | VAT accounting currency, if it differs from BT-5 |
| `tax_point_date` | BT-7 | `Date` | Value added tax point date |
| `tax_point_date_code` | BT-8 | `String` | Value added tax point date code of UNTDID 2005: `"3"` invoice date, `"35"` delivery date, `"432"` payment date. The CII reader and writer translate the codes of UNTDID 2475 that CII uses (`"5"`, `"29"`, `"72"`); a code in neither list stays as it is |
| `delivery` | BG-13 | `Delivery` | Delivery information, with the invoicing period (BG-14) and the deliver to address (BG-15) |
| `buyer_reference` | BT-10 | `String` | Buyer reference |
| `project_reference` | BT-11 | `String` | Project reference |
| `contract_reference` | BT-12 | `String` | Contract reference |
| `purchase_order_reference` | BT-13 | `String` | Purchase order reference |
| `seller_order_reference` | BT-14 | `String` | Sales order reference |
| `receiving_advice_reference` | BT-15 | `String` | Receiving advice reference |
| `despatch_advice_reference` | BT-16 | `String` | Despatch advice reference |
| `tender_or_lot_reference` | BT-17 | `String` | Tender or lot reference |
| `invoiced_object_identifier` | BT-18 | `Identifier` | Invoiced object identifier, with its scheme (BT-18-1, UNTDID 1153) |
| `buyer_accounting_reference` | BT-19 | `String` | Buyer accounting reference |
| `customization_id` | BT-24 | `String` | Specification identifier, the specification the document follows; see [Specification Identifier](/api/outgoing#specification-identifier) for those of EN 16931, XRechnung, Peppol and the ZUGFeRD profiles |
| `profile_id` | BT-23 | `String` | Business process type |
| `notes` | BG-1 | `Array<InvoiceNote>` | Invoice notes, each with its subject code |
| `payment_terms` | BT-20 | `String` | Payment terms, also without `payment_instructions` |
| `seller` | BG-4 | `Seller` | Seller |
| `buyer` | BG-7 | `Buyer` | Buyer |
| `payee` | BG-10 | `Payee` | Payee, if it is not the seller |
| `seller_tax_representative` | BG-11 | `SellerTaxRepresentative` | Seller tax representative party |
| `line_items` | BG-25 | `Array<LineItem>` | Invoice lines |
| `allowance_charges` | BG-20/21 | `Array<AllowanceCharge>` | Document-level allowances/charges |
| `preceding_invoices` | BG-3 | `Array<PrecedingInvoice>` | Preceding invoice references (CII carries one, the CII writer raises for more) |
| `additional_documents` | BG-24 | `Array<AdditionalDocument>` | Additional supporting documents and embedded attachments |
| `tax_breakdown` | BG-23 | `TaxBreakdown` | VAT breakdown |
| `monetary_totals` | BG-22 | `MonetaryTotals` | Document totals |
| `payment_instructions` | BG-16 | `PaymentInstructions` | Payment information |

### Other Document Types

```ruby
credit_note = Zugpferd::Model::CreditNote.new(number: "CN-001", issue_date: Date.today)
corrected   = Zugpferd::Model::CorrectedInvoice.new(number: "C-001", issue_date: Date.today)
self_billed = Zugpferd::Model::SelfBilledInvoice.new(number: "SB-001", issue_date: Date.today)
partial     = Zugpferd::Model::PartialInvoice.new(number: "P-001", issue_date: Date.today)
prepayment  = Zugpferd::Model::PrepaymentInvoice.new(number: "PP-001", issue_date: Date.today)
```

All document types share the same attributes (see table above). When using UBL, a credit note type code (`381`, and `81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458`, `532`) produces a `<CreditNote>` root element with its own namespace. All other codes use the standard `<Invoice>` element. In CII, the structure is identical for all type codes.

`Zugpferd::Model::DocumentTypes.class_for(type_code)` returns the model class the readers use for a type code.

## Seller (BG-4)

```ruby
seller = Zugpferd::Model::Seller.new(name: "Company GmbH")
seller.identifiers << Zugpferd::Model::Identifier.new(value: "4000001123452", scheme: "0088")
seller.electronic_address = Zugpferd::Model::Identifier.new(value: "billing@example.com", scheme: "EM")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-27 | `String` | Seller name (required) |
| `trading_name` | BT-28 | `String` | Seller trading name |
| `identifiers` | BT-29 | `Array<Identifier>` | Seller identifiers, each with its scheme (BT-29-1) |
| `legal_registration_id` | BT-30 | `Identifier` | Seller legal registration identifier, with its scheme (BT-30-1) |
| `vat_identifier` | BT-31 | `String` | Seller VAT identifier |
| `tax_registration_identifier` | BT-32 | `String` | Seller tax registration identifier, e.g. the German tax number |
| `legal_form` | BT-33 | `String` | Seller additional legal information |
| `electronic_address` | BT-34 | `Identifier` | Seller electronic address with its scheme (BT-34-1), e.g. "EM" |
| `postal_address` | BG-5 | `SellerAddress` | Seller postal address |
| `contact` | BG-6 | `SellerContact` | Seller contact |

The UBL writer raises for a seller identifier with the scheme `SEPA`, see [UBL-Specific Notes](/api/ubl#ubl-specific-notes).

## Buyer (BG-7)

```ruby
buyer = Zugpferd::Model::Buyer.new(name: "Customer AG")
buyer.identifier = Zugpferd::Model::Identifier.new(value: "4000001987658", scheme: "0088")
buyer.electronic_address = Zugpferd::Model::Identifier.new(value: "04011000-1234512345-06", scheme: "0204")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-44 | `String` | Buyer name (required) |
| `trading_name` | BT-45 | `String` | Buyer trading name |
| `identifier` | BT-46 | `Identifier` | Buyer identifier with its scheme (BT-46-1) |
| `legal_registration_id` | BT-47 | `Identifier` | Buyer legal registration identifier, with its scheme (BT-47-1) |
| `vat_identifier` | BT-48 | `String` | Buyer VAT identifier |
| `electronic_address` | BT-49 | `Identifier` | Buyer electronic address with its scheme (BT-49-1) |
| `postal_address` | BG-8 | `BuyerAddress` | Buyer postal address |
| `contact` | BG-9 | `BuyerContact` | Buyer contact |

EN 16931 allows one buyer identifier, the schemas of UBL and CII allow more. The readers take the first.

## Identifier

The data type "Identifier" of EN 16931-1, section 6.5.6: an identifier with the scheme it belongs to.

```ruby
Zugpferd::Model::Identifier.new(value: "4000001123452", scheme: "0088")
Zugpferd::Model::Identifier.new(value: "0721-880X", scheme: "IB", scheme_version: "88")
```

| Attribute | Type | Description |
|-----------|------|-------------|
| `value` | `String` | The identifier (required) |
| `scheme` | `String` | Identification scheme identifier, e.g. an ISO 6523 ICD code such as "0088", or "EM" |
| `scheme_version` | `String` | Version of the scheme. Of the identifiers of EN 16931 only the item classification identifier has one (BT-158-2) |

## InvoiceNote (BG-1)

```ruby
invoice.notes << Zugpferd::Model::InvoiceNote.new(content: "Thank you for your order", subject_code: "AAI")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `content` | BT-22 | `String` | Invoice note (required) |
| `subject_code` | BT-21 | `String` | Invoice note subject code (UNTDID 4451). UBL has no element for it: the writer puts it before the note as `#AAI#`, the reader takes it from there, as BR-CL-08 of the CEN Schematron does |

## Payee (BG-10)

Who receives the payment when that is not the seller, e.g. a factoring company.

```ruby
invoice.payee = Zugpferd::Model::Payee.new(
  name: "Factoring AG",
  identifier: Zugpferd::Model::Identifier.new(value: "4000001987658", scheme: "0088")
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-59 | `String` | Payee name (required) |
| `identifier` | BT-60 | `Identifier` | Payee identifier, with its scheme (BT-60-1). UBL refuses the scheme SEPA, which it gives the creditor identifier (BT-90) |
| `legal_registration_id` | BT-61 | `Identifier` | Payee legal registration identifier, with its scheme (BT-61-1) |

With a payee, the UBL writer writes the bank assigned creditor identifier (BT-90) at the payee instead of the seller: it belongs to the party that collects the direct debit.

## SellerTaxRepresentative (BG-11)

```ruby
invoice.seller_tax_representative = Zugpferd::Model::SellerTaxRepresentative.new(
  name: "Tax Rep GmbH",
  vat_identifier: "DE123456789",
  postal_address: Zugpferd::Model::SellerTaxRepresentativeAddress.new(country_code: "DE")
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-62 | `String` | Seller tax representative name (required) |
| `vat_identifier` | BT-63 | `String` | Seller tax representative VAT identifier |
| `postal_address` | BG-12 | `SellerTaxRepresentativeAddress` | Seller tax representative postal address |

## SellerAddress (BG-5)

```ruby
seller.postal_address = Zugpferd::Model::SellerAddress.new(country_code: "DE", city_name: "Berlin")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `country_code` | BT-40 | `String` | Seller country code (required) |
| `street_name` | BT-35 | `String` | Seller address line 1 |
| `additional_street_name` | BT-36 | `String` | Seller address line 2 |
| `address_line_3` | BT-162 | `String` | Seller address line 3 |
| `city_name` | BT-37 | `String` | Seller city |
| `postal_zone` | BT-38 | `String` | Seller post code |
| `country_subdivision` | BT-39 | `String` | Seller country subdivision, such as a federal state |

## BuyerAddress (BG-8)

```ruby
buyer.postal_address = Zugpferd::Model::BuyerAddress.new(country_code: "DE", city_name: "Munich")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `country_code` | BT-55 | `String` | Buyer country code (required) |
| `street_name` | BT-50 | `String` | Buyer address line 1 |
| `additional_street_name` | BT-51 | `String` | Buyer address line 2 |
| `address_line_3` | BT-163 | `String` | Buyer address line 3 |
| `city_name` | BT-52 | `String` | Buyer city |
| `postal_zone` | BT-53 | `String` | Buyer post code |
| `country_subdivision` | BT-54 | `String` | Buyer country subdivision, such as a federal state |

## SellerTaxRepresentativeAddress (BG-12)

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `country_code` | BT-69 | `String` | Tax representative country code (required) |
| `street_name` | BT-64 | `String` | Tax representative address line 1 |
| `additional_street_name` | BT-65 | `String` | Tax representative address line 2 |
| `address_line_3` | BT-164 | `String` | Tax representative address line 3 |
| `city_name` | BT-66 | `String` | Tax representative city |
| `postal_zone` | BT-67 | `String` | Tax representative post code |
| `country_subdivision` | BT-68 | `String` | Tax representative country subdivision, such as a federal state |

## Delivery (BG-13)

```ruby
invoice.delivery = Zugpferd::Model::Delivery.new(
  actual_delivery_date: Date.new(2024, 6, 15),
  invoicing_period: Zugpferd::Model::InvoicingPeriod.new(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30)),
  deliver_to_address: Zugpferd::Model::DeliverToAddress.new(country_code: "AT", city_name: "Wien")
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `party_name` | BT-70 | `String` | Deliver to party name |
| `location_identifier` | BT-71 | `Identifier` | Deliver to location identifier, with its scheme (BT-71-1) |
| `actual_delivery_date` | BT-72 | `Date` | Actual delivery date |
| `invoicing_period` | BG-14 | `InvoicingPeriod` | Invoicing period |
| `deliver_to_address` | BG-15 | `DeliverToAddress` | Deliver to address |

## InvoicingPeriod (BG-14)

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `start_date` | BT-73 | `Date` | Invoicing period start date |
| `end_date` | BT-74 | `Date` | Invoicing period end date |

## DeliverToAddress (BG-15)

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `country_code` | BT-80 | `String` | Deliver to country code (required) |
| `street_name` | BT-75 | `String` | Deliver to address line 1 |
| `additional_street_name` | BT-76 | `String` | Deliver to address line 2 |
| `address_line_3` | BT-165 | `String` | Deliver to address line 3 |
| `city_name` | BT-77 | `String` | Deliver to city |
| `postal_zone` | BT-78 | `String` | Deliver to post code |
| `country_subdivision` | BT-79 | `String` | Deliver to country subdivision, such as a federal state |

## SellerContact (BG-6)

```ruby
seller.contact = Zugpferd::Model::SellerContact.new(
  name: "Max Mustermann", telephone: "+49 30 12345", email: "max@example.com"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-41 | `String` | Seller contact point |
| `telephone` | BT-42 | `String` | Seller contact telephone number |
| `email` | BT-43 | `String` | Seller contact email address |

## BuyerContact (BG-9)

```ruby
buyer.contact = Zugpferd::Model::BuyerContact.new(name: "Erika Musterfrau", email: "erika@example.com")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-56 | `String` | Buyer contact point |
| `telephone` | BT-57 | `String` | Buyer contact telephone number |
| `email` | BT-58 | `String` | Buyer contact email address |

## LineItem (BG-25)

```ruby
line = Zugpferd::Model::LineItem.new(
  id: "1",
  invoiced_quantity: "10",
  unit_code: "C62",
  line_extension_amount: "1000.00"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `id` | BT-126 | `String` | Line identifier (required) |
| `invoiced_quantity` | BT-129 | `String` | Quantity (required) |
| `unit_code` | BT-130 | `String` | Unit code (required) |
| `line_extension_amount` | BT-131 | `String` | Line total (required) |
| `note` | BT-127 | `String` | Line note |
| `object_identifier` | BT-128 | `String` | Object identifier, e.g. subscription or contract number (document type code 130) |
| `object_identifier_scheme` | BT-128-1 | `String` | Scheme of the object identifier (UNTDID 1153) |
| `purchase_order_line_reference` | BT-132 | `String` | Referenced purchase order line |
| `buyer_accounting_reference` | BT-133 | `String` | Buyer accounting reference of the line |
| `period_start_date` | BT-134 | `Date` | Invoice line period start date |
| `period_end_date` | BT-135 | `Date` | Invoice line period end date |
| `item` | BG-31 | `Item` | Item information |
| `price` | BG-29 | `Price` | Price details |
| `allowance_charges` | BG-27/28 | `Array<LineAllowanceCharge>` | Allowances/charges of the line |

## LineAllowanceCharge (BG-27 / BG-28)

Allowance (BG-27) or charge (BG-28) of an invoice line. For 10 pieces at 100.00 with 10 % off, the line total (BT-131) is 900.00:

```ruby
line.allowance_charges << Zugpferd::Model::LineAllowanceCharge.new(
  charge_indicator: false,
  amount: "100.00",
  base_amount: "1000.00",
  multiplier_factor: "10",
  reason_code: "95",
  reason: "Discount"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `charge_indicator` | — | `Boolean` | `true` = charge (BG-28), `false` = allowance (BG-27) (required) |
| `amount` | BT-136/141 | `BigDecimal` | Amount without VAT (required) |
| `base_amount` | BT-137/142 | `BigDecimal` | Base amount |
| `multiplier_factor` | BT-138/143 | `BigDecimal` | Percentage |
| `reason` | BT-139/144 | `String` | Reason |
| `reason_code` | BT-140/145 | `String` | Reason code (allowance: UNTDID 5189, charge: UNTDID 7161) |

EN 16931 asks for a reason or a reason code (BR-42, BR-44). There is no VAT category here: the one of the item (BT-151) applies. The amount is already part of `line_extension_amount` (BT-131), which the writers write as given: they do not calculate it or check it. The XRechnung rules of the Schematron validation report a line total that does not match (PEPPOL-EN16931-R120).

A discount within the price (BT-147, the difference between the gross and the net price) is not read as an allowance of the line.

## Item (BG-31)

```ruby
item = Zugpferd::Model::Item.new(name: "Widget")
item.tax_category = "S"
item.tax_percent = BigDecimal("19")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-153 | `String` | Item name (required) |
| `description` | BT-154 | `String` | Item description |
| `sellers_identifier` | BT-155 | `String` | Seller's item ID |
| `buyers_identifier` | BT-156 | `String` | Buyer's item ID |
| `standard_identifier` | BT-157 | `Identifier` | Item standard identifier, with its scheme (BT-157-1) |
| `classifications` | BT-158 | `Array<Identifier>` | Item classification identifiers, each with its scheme (BT-158-1) and scheme version (BT-158-2) |
| `origin_country_code` | BT-159 | `String` | Item country of origin |
| `item_attributes` | BG-32 | `Array<ItemAttribute>` | Item attributes. Not `attributes`, which frameworks such as ActiveModel use themselves |
| `tax_category` | BT-151 | `String` | Tax category code |
| `tax_percent` | BT-152 | `BigDecimal` | Tax rate |

## Price (BG-29)

```ruby
price = Zugpferd::Model::Price.new(amount: "100.00")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `amount` | BT-146 | `String` | Item net price (required) |
| `discount_amount` | BT-147 | `BigDecimal` | Item price discount. CII writes it within the gross price and raises without one |
| `gross_amount` | BT-148 | `BigDecimal` | Item gross price |
| `base_quantity` | BT-149 | `BigDecimal` | Item price base quantity |
| `base_quantity_unit_code` | BT-150 | `String` | Unit of measure code of the base quantity |

CII has a place for the base quantity at the net and at the gross price. The CII reader takes `base_quantity` and `base_quantity_unit_code` each from the net price, and from the gross price if the net price has none. If both prices carry one and the two differ, it raises `Zugpferd::ConflictingValueError`. The CII writer writes them at the net price.

## ItemAttribute (BG-32)

```ruby
item.item_attributes << Zugpferd::Model::ItemAttribute.new(name: "Colour", value: "Black")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `name` | BT-160 | `String` | Item attribute name (required) |
| `value` | BT-161 | `String` | Item attribute value (required) |

## MonetaryTotals (BG-22)

```ruby
totals = Zugpferd::Model::MonetaryTotals.new(
  line_extension_amount: "1000.00",
  tax_exclusive_amount: "1000.00",
  tax_inclusive_amount: "1190.00",
  payable_amount: "1190.00"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `line_extension_amount` | BT-106 | `String` | Sum of line totals (required) |
| `tax_exclusive_amount` | BT-109 | `String` | Total without VAT (required) |
| `tax_inclusive_amount` | BT-112 | `String` | Total with VAT (required) |
| `payable_amount` | BT-115 | `String` | Amount due (required) |
| `prepaid_amount` | BT-113 | `BigDecimal` | Prepaid amount |
| `payable_rounding_amount` | BT-114 | `BigDecimal` | Rounding amount |
| `allowance_total_amount` | BT-107 | `BigDecimal` | Total allowances |
| `charge_total_amount` | BT-108 | `BigDecimal` | Total charges |

## TaxBreakdown (BG-23)

```ruby
breakdown = Zugpferd::Model::TaxBreakdown.new(
  tax_amount: "190.00"
)
breakdown.subtotals << Zugpferd::Model::TaxSubtotal.new(...)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `tax_amount` | BT-110 | `String` | Total tax amount (required) |
| `currency_code` | BT-110-1 | `String` | Currency of BT-110 as a document states it; `nil` (default) means the invoice currency (BT-5) |
| `subtotals` | — | `Array<TaxSubtotal>` | Tax subtotals |
| `tax_amount_in_tax_currency` | BT-111 | `BigDecimal` | Total tax amount in the VAT accounting currency (BT-6). Written only if the document has `tax_currency_code` |

An invoice with a VAT accounting currency (BT-6) carries two VAT totals, BT-110 in the document currency and BT-111 in BT-6, in either order. The readers take BT-110 by its currency, not by its position.

## TaxSubtotal

```ruby
sub = Zugpferd::Model::TaxSubtotal.new(
  taxable_amount: "1000.00",
  tax_amount: "190.00",
  category_code: "S",
  percent: BigDecimal("19")
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `taxable_amount` | BT-116 | `String` | Tax base (required) |
| `tax_amount` | BT-117 | `String` | Tax amount (required) |
| `category_code` | BT-118 | `String` | Tax category code (required) |
| `currency_code` | — | `String` | Currency of BT-116 and BT-117 as a document states it; `nil` (default) means BT-5 |
| `percent` | BT-119 | `BigDecimal` | Tax rate |
| `exemption_reason` | BT-120 | `String` | Exemption reason |
| `exemption_reason_code` | BT-121 | `String` | Exemption reason code |

## PaymentInstructions (BG-16)

```ruby
payment = Zugpferd::Model::PaymentInstructions.new(
  payment_means_code: "58",
  credit_transfers: [Zugpferd::Model::CreditTransfer.new(account_id: "DE89370400440532013000")]
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `payment_means_code` | BT-81 | `String` | Payment means code (required) |
| `payment_means_text` | BT-82 | `String` | Payment means text |
| `payment_id` | BT-83 | `String` | Payment reference |
| `credit_transfers` | BG-17 | `Array<CreditTransfer>` | Credit transfers, the accounts to pay to. Each is a payment means of its own in UBL and CII, with the payment means code |
| `payment_card` | BG-18 | `PaymentCard` | Payment card information |
| `direct_debit` | BG-19 | `DirectDebit` | Direct debit |

## CreditTransfer (BG-17)

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `account_id` | BT-84 | `String` | IBAN, or any other account. The CII writer writes what has the form of an IBAN as `ram:IBANID`, anything else as `ram:ProprietaryID` |
| `account_name` | BT-85 | `String` | Payment account name. Needs `account_id`, the writers raise without it |
| `payment_service_provider_id` | BT-86 | `String` | Payment service provider identifier, such as the BIC. Needs `account_id`, the writers raise without it |

## PaymentCard (BG-18)

```ruby
payment.payment_card = Zugpferd::Model::PaymentCard.new(account_id: "123456******1234", holder_name: "Max Mustermann")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `account_id` | BT-87 | `String` | Payment card primary account number, at most its first six and last four digits (BR-51) |
| `holder_name` | BT-88 | `String` | Payment card holder name. Needs `account_id`, the writers raise without it |
| `network_id` | — | `String` | Card network, no term of EN 16931. UBL requires it in `cac:CardAccount`; without it, the UBL writer writes `mapped-from-cii` |

## DirectDebit (BG-19)

```ruby
payment.direct_debit = Zugpferd::Model::DirectDebit.new(
  mandate_reference: "MANDATE-1",
  creditor_reference_id: "DE98ZZZ09999999999",
  debited_account_id: "DE02100100109307118603"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `mandate_reference` | BT-89 | `String` | Mandate reference identifier |
| `creditor_reference_id` | BT-90 | `String` | Bank assigned creditor identifier. UBL writes it as a party identifier with the scheme `SEPA`: of the payee if there is one, else of the seller |
| `debited_account_id` | BT-91 | `String` | Debited account identifier |

## PrecedingInvoice (BG-3)

```ruby
invoice.preceding_invoices << Zugpferd::Model::PrecedingInvoice.new(
  number: "RE-2023-001",
  issue_date: Date.new(2023, 12, 1)
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `number` | BT-25 | `String` | Preceding invoice number (required) |
| `issue_date` | BT-26 | `Date` | Preceding invoice issue date |

## AllowanceCharge (BG-20 / BG-21)

```ruby
charge = Zugpferd::Model::AllowanceCharge.new(
  charge_indicator: true,
  amount: "50.00"
)
charge.reason = "Service charge"
charge.tax_category_code = "S"
charge.tax_percent = BigDecimal("19")
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `charge_indicator` | BT-92/95 | `Boolean` | `true` = charge, `false` = allowance (required) |
| `amount` | BT-92/99 | `BigDecimal` | Amount (required) |
| `reason` | BT-97/104 | `String` | Reason |
| `reason_code` | BT-98/105 | `String` | Reason code |
| `base_amount` | BT-93/100 | `BigDecimal` | Base amount |
| `multiplier_factor` | BT-94/101 | `BigDecimal` | Percentage |
| `tax_category_code` | BT-95/102 | `String` | Tax category |
| `tax_percent` | BT-96/103 | `BigDecimal` | Tax rate |
| `currency_code` | — | `String` | Currency of the amounts as a document states it; `nil` (default) means the invoice currency (BT-5) |

## AdditionalDocument (BG-24)

Additional supporting documents and embedded attachments (e.g. timesheets, delivery notes, specifications).

```ruby
invoice.additional_documents << Zugpferd::Model::AdditionalDocument.new(
  id: "TIMESHEET-001",
  description: "Timesheet January 2026",
  content: File.binread("timesheet.pdf"),
  mime_code: "application/pdf",
  filename: "timesheet.pdf"
)
```

| Attribute | BT | Type | Description |
|-----------|-----|------|-------------|
| `id` | BT-122 | `String` | Supporting document reference (required) |
| `description` | BT-123 | `String` | Supporting document description |
| `external_uri` | BT-124 | `String` | External document location (URI) |
| `content` | BT-125 | `String` | Attached document binary content (base64-encoded on write, decoded on read) |
| `mime_code` | BT-125-1 | `String` | Attached document MIME code (e.g. `"application/pdf"`) |
| `filename` | BT-125-2 | `String` | Attached document filename |

## Hash and JSON

Every model has `to_h`, `as_json` and `to_json` (`Model::Serializable`). The keys are the attribute names above, sorted, also for unset attributes. `to_h` keeps the values of the model; `as_json` and `to_json` write a `BigDecimal` as a string of its digits, a `Date` in ISO 8601 and the content of an `AdditionalDocument` in Base64. See [Reading Documents](/guide/reading#hash-and-json).
