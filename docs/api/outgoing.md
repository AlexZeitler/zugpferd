---
outline: deep
---

# Outgoing Documents

`Zugpferd::Outgoing` holds an invoice or credit note to be issued. It uses no class of `Zugpferd::Model`: each value has a class of its own that applies its rules of EN 16931 where it is created, see [Outgoing Documents](/guide/writing#outgoing-documents) in the guide. A broken rule raises `Zugpferd::BusinessRuleError` there, one at a time:

| Attribute | Type | Description |
|-----------|------|-------------|
| `rules` | `Array<String>` | The rules, e.g. `["BR-DEC-23"]`; empty where EN 16931 requires a value by its cardinality only, e.g. the card number (BT-87) in BG-18 |
| `business_term` | `String` | The business term or group, e.g. `"BT-131"` |
| `value` | `String, nil` | The value as given, if the rule is about one |

A value of another class, e.g. a `Model::Seller` as the seller, raises `ArgumentError`.

Every class of `Outgoing` below but the builders is a `Data` class (`Data.define`), which is all they share:

- They are frozen, and their arrays and hashes too.
- Two with the same values are equal, also two documents.
- They have `to_h` (one level deep) and pattern matching, which reaches through the nesting.
- `with` returns a copy that is created and checked as by `new`, on every Ruby the gem supports. Ruby 3.2's own `Data#with` would skip the checks; `Zugpferd::Outgoing::CheckedCopy` replaces it.
- The derived values of a `BillingDocument`, such as `amount_due`, are methods, not members, so they cannot be given.

```ruby
credit_note = invoice.with(number: "GS-1", type_code: "381")  # same lines and totals
invoice.with(lines: [])                                       # raises BusinessRuleError (BR-16)

case document
in { lines: [*, { vat_category: { code: "E" } }, *] } then puts "has an exempt line"
end
```

The writers take a `BillingDocument` as it is: they call `BillingDocument#to_billing_document`, which returns the `Zugpferd::Model` document with the derived values. It is not named `to_model`, which has a meaning of its own in Rails.

## BillingDocument

```ruby
document = Zugpferd::Outgoing::BillingDocument.new(target:, number:, issue_date:, seller:, buyer:, lines:, **optional)
xml = document.to_xml
```

For invoices and credit notes alike: a credit note type code (BT-3) such as `"381"` makes it a credit note.

| Argument | BT | Type | Description |
|----------|-----|------|-------------|
| `number` | BT-1 | `String` | Invoice number (required) |
| `issue_date` | BT-2 | `Date` | Issue date (required) |
| `seller` | BG-4 | `Seller` | Seller (required) |
| `buyer` | BG-7 | `Buyer` | Buyer (required) |
| `lines` | BG-25 | `Array<Line>` | Lines, at least one (required, BR-16) |
| `type_code` | BT-3 | `String` | Type code (default: `"380"`) |
| `currency_code` | BT-5 | `String` | Currency of every amount but BT-111 (default: `"EUR"`) |
| `allowance_charges` | BG-20/21 | `Array<AllowanceCharge>` | Document level allowances and charges |
| `prepaid_amount` | BT-113 | amount | Paid amount |
| `rounding_amount` | BT-114 | amount | Rounding amount |
| `vat_amounts` | BT-117 | `Hash{VatCategory => amount}` | VAT amount per category as you give it, instead of the derived one, see below |
| `tax_currency_code` | BT-6 | `String` | VAT accounting currency |
| `tax_amount_in_tax_currency` | BT-111 | amount | VAT total in BT-6, given, as it needs the exchange rate |
| `invoicing_period` | BG-14 | `InvoicingPeriod` | Invoicing period |
| `due_date` | BT-9 | `Date` | Payment due date |
| `delivery_date` | BT-72 | `Date` | Actual delivery date |
| `deliver_to_address` | BG-15 | `DeliverToAddress` | Deliver to address |
| `payment_instructions` | BG-16 | `PaymentInstructions` | Payment instructions |
| `payment_terms` | BT-20 | `String` | Payment terms |
| `preceding_invoices` | BG-3 | `Array<PrecedingInvoice>` | Preceding invoices |
| `additional_documents` | BG-24 | `Array<AdditionalDocument>` | Supporting documents |
| `notes` | BG-1 | `Array<InvoiceNote>` | Invoice notes, each with its text (BT-22, required) and subject code (BT-21); `invoice.note(content:, subject_code:)` in `build` adds one |
| `profile_id`, `buyer_reference`, `purchase_order_reference`, `seller_order_reference`, `contract_reference`, `project_reference`, `buyer_accounting_reference` | BT-24, BT-23, BT-10, BT-13, BT-14, BT-12, BT-11, BT-19 | `String` | As in [the data model](/api/models#billingdocument-module) |
| `target` | BT-24 and the syntax | `Symbol`, `Outgoing::Target` | What the document is issued for, required: e.g. `:xrechnung_3_0_ubl`, `:zugferd_basic`. BT-24 follows from it, `to_xml` and `to_pdf` use it, and the limits of its syntax apply where the document is built |

Derived, each with its rule:

| Method | BT | Derived as |
|--------|-----|------------|
| `line_net_total` | BT-106 | Σ BT-131 (BR-CO-10) |
| `allowance_total` | BT-107 | Σ BT-92, `nil` without allowances (BR-CO-11) |
| `charge_total` | BT-108 | Σ BT-99, `nil` without charges (BR-CO-12) |
| `total_without_vat` | BT-109 | BT-106 − BT-107 + BT-108 (BR-CO-13) |
| `vat_breakdown` | BG-23 | One `Model::TaxSubtotal` per VAT category and rate: BT-116 as Σ of lines, charges and allowances (x-08), BT-117 as given in `vat_amounts`, else BT-116 × rate / 100, rounded half up (BR-CO-17) |
| `vat_total` | BT-110 | Σ BT-117 (BR-CO-14) |
| `total_with_vat` | BT-112 | BT-109 + BT-110 (BR-CO-15) |
| `amount_due` | BT-115 | BT-112 − BT-113 + BT-114 (BR-CO-16) |

A VAT amount in `vat_amounts` is for a category that a line, allowance or charge has. It differs from BT-116 × rate / 100, rounded, by less than 1.00, as the UBL Schematron checks BR-CO-17 (the CII one also takes 1.00), and is 0 for a category at 0 % or without a rate, where the Schematron would take up to 0.49. The breakdown is checked when the document is created: two exemption reasons for one category and rate (x-01) or a VAT amount that breaks BR-CO-17 raise there.

## BillingDocument.build

```ruby
document, warnings = Zugpferd::Outgoing::BillingDocument.build(target: :xrechnung_3_0_ubl, number: "RE-1", issue_date: Date.today) do |invoice|
  invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
    seller.postal_address(country_code: "DE")
  end
  invoice.buyer(name: "Buyer AG") { |buyer| buyer.postal_address(country_code: "DE") }
  invoice.line(id: "1", ..., vat_category: Zugpferd::Outgoing::VatCategory.standard(19)) do |line|
    line.allowance(amount: "10.00", reason: "Discount")
  end
end
```

Takes the arguments of `BillingDocument.new` that are no collection, yields a `BillingDocumentBuilder` and returns the frozen `BillingDocument` and its warnings as a pair (`Outgoing::Built`). The builders hold no rules: each value is created by its constructor where it is given, a party when its block ends.

| `BillingDocumentBuilder` | Adds or sets |
|--------------------------|--------------|
| `vat_category(code, rate = nil, exemption_reason:, exemption_reason_code:)` | Returns a `VatCategory` |
| `seller(**)` | The `Seller`; the block gets a `SellerBuilder` with `postal_address(**)`, `contact(**)`, `identifier(value:, scheme:)` (one per call), `electronic_address(value:, scheme:)` and a writer for each argument of `Seller.new` |
| `buyer(**)` | The `Buyer`; the block gets a `BuyerBuilder` with `postal_address(**)`, `contact(**)`, `identifier(value:, scheme:)`, `electronic_address(value:, scheme:)` and a writer for each argument of `Buyer.new` |
| `line(**)` | A `Line`; the block gets a `LineBuilder` with `allowance(**)`, `charge(**)`, `period(start_date:, end_date:)` and a writer for each argument of `Line.new` |
| `allowance(**)`, `charge(**)` | A document level `AllowanceCharge` |
| `vat_amount(vat_category, amount)` | The VAT amount (BT-117) of that category |
| `invoicing_period(start_date:, end_date:)` | The `InvoicingPeriod` |
| `deliver_to_address(**)`, `payment_instructions(**)` | The `DeliverToAddress` or `PaymentInstructions` |
| `preceding_invoice(**)`, `additional_document(**)` | A `PrecedingInvoice` or `AdditionalDocument` |
| `number=`, `due_date=`, `prepaid_amount=` and the other arguments of `BillingDocument.new` that are no collection | That value |

## Seller and Buyer

```ruby
Zugpferd::Outgoing::Seller.new(
  name: "Seller GmbH", vat_identifier: "DE123456789",
  postal_address: Zugpferd::Outgoing::SellerAddress.new(country_code: "DE", city_name: "Berlin"),
  identifiers: [Zugpferd::Outgoing::Identifier.new(value: "4000001123452", scheme: "0088")]
)
Zugpferd::Outgoing::Buyer.new(name: "Buyer AG", postal_address: Zugpferd::Outgoing::BuyerAddress.new(country_code: "DE"))
```

| Argument | Seller (BG-4) | Buyer (BG-7) | Type |
|----------|---------------|--------------|------|
| `name` | BT-27 (required, BR-06) | BT-44 (required, BR-07) | `String` |
| `postal_address` | BG-5 (required, BR-08) | BG-8 (required, BR-10) | `SellerAddress` / `BuyerAddress` |
| `identifiers` | BT-29, any number | — | `Array<Identifier>` |
| `identifier` | — | BT-46 | `Identifier` |
| `legal_registration_id` | BT-30 | BT-47 | `String`, written without a scheme |
| `vat_identifier` | BT-31 | BT-48 | `String` |
| `trading_name` | BT-28 | BT-45 | `String` |
| `tax_registration_identifier` | BT-32 | — | `String` |
| `legal_form` | BT-33 | — | `String` |
| `electronic_address` | BT-34 | BT-49 | `Identifier` |
| `contact` | BG-6 | BG-9 | `SellerContact` / `BuyerContact` |

A seller has a seller identifier (BT-29), a legal registration identifier (BT-30) or a VAT identifier (BT-31), so that the buyer can identify it (BR-CO-26). A name of `nil`, `""` or only blanks counts as missing.

`Identifier.new(value:, scheme: nil)` holds an identifier with its scheme, e.g. `"0088"` or `"EM"` for an email address. `SellerContact` and `BuyerContact` take `name:`, `telephone:` and `email:`, all optional.

## Addresses

`SellerAddress` (BG-5), `BuyerAddress` (BG-8) and `DeliverToAddress` (BG-15) take the same arguments; each requires the country code with its own rule:

| Argument | SellerAddress | BuyerAddress | DeliverToAddress |
|----------|---------------|--------------|------------------|
| `country_code` (required) | BT-40 (BR-09) | BT-55 (BR-11) | BT-80 (BR-57) |
| `street_name` | BT-35 | BT-50 | BT-75 |
| `additional_street_name` | BT-36 | BT-51 | BT-76 |
| `address_line_3` | BT-162 | BT-163 | BT-165 |
| `city_name` | BT-37 | BT-52 | BT-77 |
| `postal_zone` | BT-38 | BT-53 | BT-78 |
| `country_subdivision` | BT-39 | BT-54 | BT-79 |

## PaymentInstructions

```ruby
Zugpferd::Outgoing::PaymentInstructions.new(payment_means_code: "58", account_id: "DE89370400440532013000")
```

Takes `payment_means_code:` (BT-81, required), `payment_id:` (BT-83), the credit transfer (BG-17) with `account_id:` (BT-84), `account_name:` (BT-85) and `payment_service_provider_id:` (BT-86), the payment card (BG-18) with `card_account_id:` (BT-87), `card_holder_name:` (BT-88) and `card_network_id:`, and the direct debit (BG-19) with `mandate_reference:` (BT-89), `creditor_reference_id:` (BT-90) and `debited_account_id:` (BT-91). The writers get them as [`Model::PaymentInstructions`](/api/models) with a `CreditTransfer`, a `PaymentCard` and a `DirectDebit`. BT-85 and BT-86 need BT-84 (BR-50), BT-88 needs BT-87, which EN 16931 requires in the payment card information (BG-18).

## PrecedingInvoice and AdditionalDocument

`PrecedingInvoice.new(number:, issue_date: nil)` is a preceding invoice (BG-3, BT-25 and BT-26). `AdditionalDocument.new(id:, description:, external_uri:, content:, mime_code:, filename:)` is a supporting document (BG-24, BT-122 to BT-125-2), `content` the raw bytes of the attached file.

## Line

```ruby
Zugpferd::Outgoing::Line.new(
  id: "1", quantity: 10, unit_code: "HUR", net_amount: "1000.00", net_price: "100.00",
  item_name: "Consulting", vat_category: Zugpferd::Outgoing::VatCategory.standard(19)
)
```

| Argument | BT | Type | Description |
|----------|-----|------|-------------|
| `id` | BT-126 | `String` | Line identifier (required) |
| `quantity` | BT-129 | decimal | Invoiced quantity (required) |
| `unit_code` | BT-130 | `String` | Unit of measure, also of the price base quantity (required) |
| `net_amount` | BT-131 | amount | Line net amount, given (required), see below |
| `net_price` | BT-146 | unit price | Item net price (required) |
| `item_name` | BT-153 | `String` | Item name (required) |
| `vat_category` | BT-151/152 | `VatCategory` | VAT category and rate (required) |
| `price_base_quantity` | BT-149 | decimal | Price base quantity, in `unit_code` |
| `item_description` | BT-154 | `String` | Item description |
| `sellers_item_identifier` | BT-155 | `String` | Seller's item identifier |
| `note` | BT-127 | `String` | Line note |
| `object_identifier` | BT-128 | `String` | Line object identifier |
| `object_identifier_scheme` | BT-128-1 | `String` | Its scheme |
| `period` | BG-26 | `InvoiceLinePeriod` | Invoice line period |
| `allowance_charges` | BG-27/28 | `Array<LineAllowanceCharge>` | Line allowances and charges |

The net amount lies at most 0.02 from quantity × net price / price base quantity + charges − allowances, as XRechnung checks it (PEPPOL-EN16931-R120); a price base quantity of 0 counts as 1. How to round is yours, within that slack.

## AllowanceCharge and LineAllowanceCharge

```ruby
Zugpferd::Outgoing::AllowanceCharge.new(charge: false, amount: "50.00", vat_category: standard, reason: "Discount")
Zugpferd::Outgoing::LineAllowanceCharge.new(charge: true, amount: "25.00", reason: "Packaging")
```

| Argument | AllowanceCharge (BG-20/21) | LineAllowanceCharge (BG-27/28) | Type |
|----------|----------------------------|--------------------------------|------|
| `charge` | `true` for a charge (required) | `true` for a charge (required) | `Boolean` |
| `amount` | BT-92/99 (required) | BT-136/141 (required) | amount |
| `vat_category` | BT-95/102, BT-96/103 (required) | — the line's applies | `VatCategory` |
| `base_amount` | BT-93/100 | BT-137/142 | amount |
| `percentage` | BT-94/101 | BT-138/143 | decimal |
| `reason` | BT-97/104 | BT-139/144 | `String` |
| `reason_code` | BT-98/105 | BT-140/145 | `String` |

## VatCategory

```ruby
Zugpferd::Outgoing::VatCategory.standard(19)
Zugpferd::Outgoing::VatCategory.exempt(reason_code: "VATEX-EU-132")
Zugpferd::Outgoing::VatCategory.not_subject(reason: "Not subject to VAT")
Zugpferd::Outgoing::VatCategory.new(code: "S", rate: 19)  # the same as .standard(19)
```

| Named constructor | Code | Rate | Exemption reason (`reason:`, `reason_code:`) | Rules |
|-------------------|------|------|----------------------------------------------|-------|
| `standard(rate)` | S | above 0 | none | BR-S-05 to 07, BR-S-10 |
| `zero_rated` | Z | 0 | none | BR-Z-05 to 07, BR-Z-10 |
| `exempt(...)` | E | 0 | required | BR-E-05 to 07, BR-E-10 |
| `reverse_charge(...)` | AE | 0 | required | BR-AE-05 to 07, BR-AE-10 |
| `intra_community(...)` | K | 0 | required | BR-IC-05 to 07, BR-IC-10 |
| `export(...)` | G | 0 | required | BR-G-05 to 07, BR-G-10 |
| `not_subject(...)` | O | none | required | BR-O-05 to 07, BR-O-10 |
| `canary_islands(rate)` | L | above 0 (the CII rules allow no 0) | none | BR-AF-05 to 07, BR-AF-10 |
| `ceuta_and_melilla(rate)` | M | 0 or more | none | BR-AG-05 to 07, BR-AG-10 |

`VatCategory.new` takes `code:`, `rate:`, `exemption_reason:` and `exemption_reason_code:`. B (split payment) is refused: BR-B-01 allows it in domestic Italian invoices only, which `Outgoing` does not support.

As every outgoing value, it is a `Data` class, and `with` checks the rules again:

```ruby
standard = Zugpferd::Outgoing::VatCategory.standard(19)
standard.with(rate: 7)   # S at 7 %
standard.with(rate: 0)   # raises BusinessRuleError (BR-S-05 to BR-S-07)

case category
in { code: "E", exemption_reason_code: } then puts exemption_reason_code
end
```

## InvoicingPeriod and InvoiceLinePeriod

```ruby
Zugpferd::Outgoing::InvoicingPeriod.new(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
Zugpferd::Outgoing::InvoiceLinePeriod.new(start_date: Date.new(2024, 6, 1))
```

A start date, an end date or both, the end not before the start. Two classes, so that each error names the rule of its period:

| Class | Group | A date at least | End not before start |
|-------|-------|-----------------|----------------------|
| `InvoicingPeriod` | BG-14 | BR-CO-19 | BR-29 |
| `InvoiceLinePeriod` | BG-26 | BR-CO-20 | BR-30 |

## Amount and UnitPrice

`Zugpferd::Outgoing::Amount.coerce(business_term, value)` takes a value as the models do and refuses more than two decimals, with the BR-DEC rule of the business term. `Zugpferd::Outgoing::UnitPrice.coerce("BT-146", value)` takes any number of decimals and refuses a negative price (BR-27). The classes above use them; "amount" and "unit price" in the tables mean these rules.
