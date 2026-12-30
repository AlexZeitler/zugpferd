---
outline: deep
---

# Outgoing Documents

`Zugpferd::Outgoing` holds an invoice or credit note to be issued. It uses no class of `Zugpferd::Model`: each value has a class of its own that applies its rules where it is created, see [Outgoing Documents](/guide/writing#outgoing-documents) in the guide.

**What it guarantees.** `Outgoing` refuses what the validator of the document's specification identifier (BT-24) rejects, among the rules of EN 16931 as the CEN Schematron checks them and the rules of Peppol that XRechnung adopted, and refuses no more. For an XRechnung that is what KoSIT validates: e.g. an allowance amount that is not base amount × percentage is refused (PEPPOL-EN16931-R040, fatal), a line net amount that is not quantity × price is a warning (PEPPOL-EN16931-R120), and so is a unit code outside the code list (BR-CL-23), which CEN refuses in an EN 16931 invoice. A rule of Peppol in a document that is no XRechnung, which its validator does not check, is a warning where values contradict each other. What is not refused is in [`warnings`](#warnings). It does not check the rules a CIUS adds on top, e.g. the buyer reference or the seller contact XRechnung requires (BR-DE-15, BR-DE-2); validate against the specification you send, see [Validation](/guide/validation).

A broken rule raises `Zugpferd::BusinessRuleError` where the value is created, one at a time. A rule whose level depends on the specification identifier, see [Rules by Specification](#rules-by-specification), raises where the document is created, when its identifier is known:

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
document = Zugpferd::Outgoing::BillingDocument.new(number:, issue_date:, specification_identifier:, seller:, buyer:, lines:, **optional)
xml = Zugpferd::UBL::Writer.new.write(document)
```

For invoices and credit notes alike: a credit note type code (BT-3) such as `"381"` makes it a credit note.

| Argument | BT | Type | Description |
|----------|-----|------|-------------|
| `number` | BT-1 | `String` | Invoice number (required, BR-02) |
| `issue_date` | BT-2 | `Date` | Issue date (required, BR-03) |
| `specification_identifier` | BT-24 | `String` | The specification the invoice follows, required (BR-01): no default, so that a forgotten one fails where the document is built. A constant of `BillingDocument` for each, e.g. `BillingDocument::XRECHNUNG_3_0`, see [Specification Identifier](#specification-identifier) |
| `seller` | BG-4 | `Seller` | Seller (required) |
| `buyer` | BG-7 | `Buyer` | Buyer (required) |
| `payee` | BG-10 | `Payee` | Payee, if it is not the seller |
| `seller_tax_representative` | BG-11 | `SellerTaxRepresentative` | Seller tax representative party |
| `lines` | BG-25 | `Array<Line>` | Lines, at least one (required, BR-16) |
| `type_code` | BT-3 | `String` | Type code (default: `"380"`, required, BR-04) |
| `currency_code` | BT-5 | `String` | Currency of every amount but BT-111 (default: `"EUR"`, required, BR-05) |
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
| `business_process_type`, `buyer_reference`, `purchase_order_reference`, `seller_order_reference`, `contract_reference`, `project_reference`, `buyer_accounting_reference` | BT-23, BT-10, BT-13, BT-14, BT-12, BT-11, BT-19 | `String` | As in [the data model](/api/models#billingdocument-module) |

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

### Specification Identifier

The specification identifier (BT-24) says which specification the invoice follows: EN 16931 alone, or a CIUS or profile that narrows it. The recipient's validator picks its rules by it, so it has to match the rules the invoice is written for. It has no default: a document without one is refused (BR-01), so that a forgotten one does not turn an intended XRechnung into an invoice the recipient rejects. `BillingDocument` has a constant for each, so that nobody types a URN:

| Specification | Constant of `BillingDocument` | `specification_identifier` | Source |
|---------------|-------------------------------|----------------------------|--------|
| EN 16931 alone; also ZUGFeRD and Factur-X profile EN 16931 | `EN16931` | `urn:cen.eu:en16931:2017` | EN 16931-1, Mustangproject `Profiles.java` |
| XRechnung 3.0, for the German public sector | `XRECHNUNG_3_0` | `urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0` | XRechnung Schematron `common.sch` (`XR-CIUS-ID`); BR-DE-21 checks it |
| XRechnung 3.0 with the XRechnung extension | `XRECHNUNG_3_0_EXTENSION` | `urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0` | XRechnung Schematron (`XR-EXTENSION-ID`) |
| Peppol BIS Billing 3.0 | `PEPPOL_BILLING_3_0` | `urn:cen.eu:en16931:2017#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0` | XRechnung test suite |
| ZUGFeRD / Factur-X profile BASIC | `ZUGFERD_BASIC` | `urn:cen.eu:en16931:2017#compliant#urn:factur-x.eu:1p0:basic` | Mustangproject `Profiles.java` |
| ZUGFeRD / Factur-X profile EXTENDED | `ZUGFERD_EXTENDED` | `urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended` | Mustangproject `Profiles.java` |

XRechnung's procurement profile CVD (`XR-CVD-ID`) is not for `Outgoing`: it requires the tender or lot reference (BT-17) and a line with a vehicle category, an item classification identifier (BT-158) with the scheme `CVD` and an item attribute (BT-160), which `Outgoing` does not hold (BR-DE-CVD-01 to BR-DE-CVD-03).

`compliant` means the CIUS or profile only narrows EN 16931, `conformant` that it adds to it, as the XRechnung extension and EXTENDED do. The ZUGFeRD and Factur-X profiles MINIMUM and BASIC WL are no invoices under EN 16931 and are not for `Outgoing`. For a ZUGFeRD or Factur-X PDF, choose the identifier of the profile you embed with, see [PDF Embedding](/guide/pdf-embedding). The XRechnung identifiers carry the version, `3.0` as of the vendored Schematron.

It names the specification, and it decides the level of the rules whose level differs between specifications, see [Rules by Specification](#rules-by-specification).

## BillingDocument.build

```ruby
document = Zugpferd::Outgoing::BillingDocument.build(
  number: "RE-1", issue_date: Date.today, specification_identifier: Zugpferd::Outgoing::BillingDocument::XRECHNUNG_3_0
) do |invoice|
  invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
    seller.postal_address(country_code: "DE")
  end
  invoice.buyer(name: "Buyer AG") { |buyer| buyer.postal_address(country_code: "DE") }
  invoice.line(id: "1", ..., vat_category: Zugpferd::Outgoing::VatCategory.standard(19)) do |line|
    line.allowance(amount: "10.00", reason: "Discount")
  end
end
```

Takes the arguments of `BillingDocument.new` that are no collection, yields a `BillingDocumentBuilder` and returns the frozen `BillingDocument`. The builders hold no rules: each value is created by its constructor where it is given, a party when its block ends.

| `BillingDocumentBuilder` | Adds or sets |
|--------------------------|--------------|
| `vat_category(code, rate = nil, exemption_reason:, exemption_reason_code:)` | Returns a `VatCategory` |
| `seller(**)` | The `Seller`; the block gets a `SellerBuilder` with `postal_address(**)`, `contact(**)`, `identifier(value:, scheme:)` (one per call), `legal_registration_id(value:, scheme:)`, `electronic_address(value:, scheme:)` and a writer for each argument of `Seller.new` |
| `buyer(**)` | The `Buyer`; the block gets a `BuyerBuilder` with `postal_address(**)`, `contact(**)`, `identifier(value:, scheme:)`, `legal_registration_id(value:, scheme:)`, `electronic_address(value:, scheme:)` and a writer for each argument of `Buyer.new` |
| `line(**)` | A `Line`; the block gets a `LineBuilder` with `allowance(**)`, `charge(**)`, `period(start_date:, end_date:)` and a writer for each argument of `Line.new` |
| `allowance(**)`, `charge(**)` | A document level `AllowanceCharge` |
| `note(content:, subject_code: nil)` | An `InvoiceNote` |
| `payee(**)` | The `Payee` |
| `seller_tax_representative(name:, vat_identifier:, postal_address:)` | The `SellerTaxRepresentative`; `postal_address` takes the arguments of `SellerTaxRepresentativeAddress.new` as a Hash |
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
| `legal_registration_id` | BT-30, with its scheme | BT-47, with its scheme | `Identifier` |
| `vat_identifier` | BT-31 | BT-48 | `String` |
| `trading_name` | BT-28 | BT-45 | `String` |
| `tax_registration_identifier` | BT-32 | — | `String` |
| `legal_form` | BT-33 | — | `String` |
| `electronic_address` | BT-34 | BT-49 | `Identifier` |
| `contact` | BG-6 | BG-9 | `SellerContact` / `BuyerContact` |

A seller has a seller identifier (BT-29), a legal registration identifier (BT-30) or a VAT identifier (BT-31), so that the buyer can identify it (BR-CO-26). A name of `nil`, `""` or only blanks counts as missing.

`Identifier.new(value:, scheme: nil)` holds an identifier with its scheme, e.g. `"0088"` or `"EM"` for an email address. The scheme of a seller or buyer identifier is of ISO 6523 ICD (BR-CL-10), that of a legal registration identifier as well (BR-CL-11), that of an electronic address of the EAS code list (BR-CL-25). `SellerContact` and `BuyerContact` take `name:`, `telephone:` and `email:`, all optional.

## Payee and SellerTaxRepresentative

```ruby
Zugpferd::Outgoing::Payee.new(name: "Factoring AG", identifier: Zugpferd::Outgoing::Identifier.new(value: "4000001987658", scheme: "0088"))
Zugpferd::Outgoing::SellerTaxRepresentative.new(
  name: "Tax Rep GmbH", vat_identifier: "DE987654321",
  postal_address: Zugpferd::Outgoing::SellerTaxRepresentativeAddress.new(country_code: "DE")
)
```

| Argument | Payee (BG-10) | SellerTaxRepresentative (BG-11) | Type |
|----------|---------------|---------------------------------|------|
| `name` | BT-59 (required, BR-17) | BT-62 (required, BR-18) | `String` |
| `identifier` | BT-60, with its scheme | — | `Identifier` |
| `legal_registration_id` | BT-61, with its scheme | — | `Identifier` |
| `vat_identifier` | — | BT-63 (required, BR-56) | `String` |
| `postal_address` | — | BG-12 (required, BR-19) | `SellerTaxRepresentativeAddress` |

The payee differs from the seller in its name, identifier and legal registration identifier, each compared by value without the scheme, as the CII Schematron does (BR-17); without a payee, the seller is paid. The VAT identifier of the tax representative stands in for the seller's where a VAT category requires one, see [Rules of the Document](#rules-of-the-document).

## Addresses

`SellerAddress` (BG-5), `BuyerAddress` (BG-8), `SellerTaxRepresentativeAddress` (BG-12) and `DeliverToAddress` (BG-15) take the same arguments; each requires the country code with its own rule:

| Argument | SellerAddress | BuyerAddress | SellerTaxRepresentativeAddress | DeliverToAddress |
|----------|---------------|--------------|--------------------------------|------------------|
| `country_code` (required) | BT-40 (BR-09) | BT-55 (BR-11) | BT-69 (BR-20) | BT-80 (BR-57) |
| `street_name` | BT-35 | BT-50 | BT-64 | BT-75 |
| `additional_street_name` | BT-36 | BT-51 | BT-65 | BT-76 |
| `address_line_3` | BT-162 | BT-163 | BT-164 | BT-165 |
| `city_name` | BT-37 | BT-52 | BT-66 | BT-77 |
| `postal_zone` | BT-38 | BT-53 | BT-67 | BT-78 |
| `country_subdivision` | BT-39 | BT-54 | BT-68 | BT-79 |

## PaymentInstructions

```ruby
Zugpferd::Outgoing::PaymentInstructions.new(payment_means_code: "58", account_id: "DE89370400440532013000")
```

Takes `payment_means_code:` (BT-81, required), `payment_id:` (BT-83), the credit transfer (BG-17) with `account_id:` (BT-84), `account_name:` (BT-85) and `payment_service_provider_id:` (BT-86), the payment card (BG-18) with `card_account_id:` (BT-87), `card_holder_name:` (BT-88) and `card_network_id:`, and the direct debit (BG-19) with `mandate_reference:` (BT-89), `creditor_reference_id:` (BT-90) and `debited_account_id:` (BT-91). The writers get them as [`Model::PaymentInstructions`](/api/models) with a `CreditTransfer`, a `PaymentCard` and a `DirectDebit`. BT-85 and BT-86 need BT-84 (BR-50), BT-88 needs BT-87, which EN 16931 requires in the payment card information (BG-18). A credit transfer (payment means code 30 or 58) needs the account (BT-84, BR-61), a direct debit (49 or 59) the mandate reference (BT-89, PEPPOL-EN16931-R061).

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

The net amount lies at most 0.02 from quantity × net price / price base quantity + charges − allowances, as XRechnung checks it (PEPPOL-EN16931-R120); otherwise it is a warning, see [Rules by Specification](#rules-by-specification). How to round is yours, within that slack. The price base quantity is above 0 (PEPPOL-EN16931-R121), which is fatal for an XRechnung.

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

Each has a reason or a reason code, or both (BR-33, BR-38, BR-42, BR-44 and BR-CO-21 to BR-CO-24). A base amount and a percentage come together (PEPPOL-EN16931-R041, R042), and the amount is base amount × percentage / 100, give or take 0.02, as XRechnung checks it (PEPPOL-EN16931-R040). These three are fatal for an XRechnung and warnings otherwise, see [Rules by Specification](#rules-by-specification).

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

## Codes

Every code an outgoing value takes is checked against its code list of EN 16931, and raises `BusinessRuleError` with the rule if it is not in the list: where it is given, or, for the codes whose level depends on the specification identifier (unit codes, schemes of identifiers and electronic addresses, MIME codes), where the document is created, see [Rules by Specification](#rules-by-specification). A code passes if both the UBL and the CII Schematron take it, so that the document can be written in either syntax; in the vendored CEN Schematron 1.3.15 the lists of `Outgoing`'s codes differ only in the country codes (UBL has `SS`, CII `AN`) and in the note subject codes (CII has 18 more). Whitespace around a code does not count, except in a MIME code, and case does not count in a VAT exemption reason code, as in the Schematron. The complete lists are in `lib/zugpferd/ubl/code_lists.rb` and `lib/zugpferd/cii/code_lists.rb`, generated from the Schematron by `bin/generate-code-lists`.

The names below are those of the European Commission's EN 16931 code lists, version 18, in use from 2026-11-15: the Excel file is the normative one, the Genericode files come alongside and include EAS and VATEX, see the [Registry of supporting artefacts to implement EN16931](https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/Registry+of+supporting+artefacts+to+implement+EN16931).

| Argument | BT | Rule | Code list |
|----------|-----|------|-----------|
| `type_code` | BT-3 | BR-CL-01 | Invoice and credit note codes of UNTDID 1001, see [Type Codes](#type-codes) |
| `currency_code`, `tax_currency_code` | BT-5, BT-6 | BR-CL-04, BR-CL-05 | ISO 4217 alpha-3, e.g. `EUR`, `CHF`, `USD` |
| `country_code` of each address | BT-40, BT-55, BT-69, BT-80 | BR-CL-14 | ISO 3166-1 alpha-2, e.g. `DE`, `AT`; the list has `1A` and `XI` too |
| `vat_identifier` of seller, buyer, tax representative | BT-31, BT-48, BT-63 | BR-CO-09 | Starts with the ISO 3166-1 alpha-2 code of the issuing country, for Greece also `EL`: `DE123456789` |
| `payment_means_code` | BT-81 | BR-CL-16 | UNTDID 4461, see [Payment Means](#payment-means) |
| `exemption_reason_code` of a `VatCategory` | BT-121 | BR-CL-22 | VATEX, see [VAT Exemption Reasons](#vat-exemption-reasons) |
| `reason_code` of an allowance | BT-98, BT-140 | BR-CL-19 | UNTDID 5189, see [Allowance and Charge Reasons](#allowance-and-charge-reasons) |
| `reason_code` of a charge | BT-105, BT-145 | BR-CL-20 | UNTDID 7161, see [Allowance and Charge Reasons](#allowance-and-charge-reasons) |
| `unit_code` of a `Line` | BT-130 | BR-CL-23 | UN/ECE Recommendation 20 with Recommendation 21, see [Units](#units) |
| `object_identifier_scheme` of a `Line` | BT-128-1 | BR-CL-07 | UNTDID 1153: `AAA` order acknowledgement document identifier, `AAG` offer number, `CT` contract number, `DQ` delivery note number, `IV` invoice document identifier, `ON` order document identifier (buyer assigned), `VN` order number (vendor) |
| `scheme` of an `Identifier` as seller, buyer or payee identifier | BT-29-1, BT-46-1, BT-60-1 | BR-CL-10 | ISO 6523 ICD: `0088` EAN Location Code, `0060` Data Universal Numbering System (D-U-N-S Number), `0204` Leitweg-ID, `0002` System Information et Repertoire des Entreprise et des Etablissements: SIRENE. `SEPA` is refused: the UBL writer writes the creditor identifier (BT-90) with it |
| `scheme` of the payee legal registration identifier | BT-61-1 | BR-CL-11 | ISO 6523 ICD, as above |
| `scheme` of an electronic address | BT-34-1, BT-49-1 | BR-CL-25 | Electronic Address Scheme (EAS): `EM` Electronic mail (SMPT), `0088` EAN Location Code, `0204` Leitweg-ID, `9930` Germany VAT number, `0060` Data Universal Numbering System (D-U-N-S Number). Required (BR-62, BR-63) |
| `mime_code` of an `AdditionalDocument` | BT-125-1 | BR-CL-24 | Exactly these: `application/pdf`, `image/png`, `image/jpeg`, `text/csv`, `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`, `application/vnd.oasis.opendocument.spreadsheet` |
| `subject_code` of an `InvoiceNote` | BT-21 | BR-CL-08 | UNTDID 4451, e.g. `AAI`, `REG`, `SUR`; the full list is in the generated files. The UBL Schematron takes fewer codes than the CII one, and only those of both pass |

### Type Codes

| Code | Name | Model class |
|------|------|-------------|
| `380` | Commercial invoice | `Invoice` |
| `381` | Credit note | `CreditNote` |
| `384` | Corrected invoice | `CorrectedInvoice` |
| `389` | Self-billed invoice | `SelfBilledInvoice` |
| `326` | Partial invoice | `PartialInvoice` |
| `386` | Prepayment invoice | `PrepaymentInvoice` |

The other credit note codes EN 16931 allows (`81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458`, `532`) make a `CreditNote` too, see [the data model](/api/models#supported-type-codes). XRechnung recommends `326`, `380`, `381`, `384` and `389` only (BR-DE-17, a warning).

### Payment Means

| Code | Name | Needs |
|------|------|-------|
| `58` | SEPA credit transfer | `account_id` (BR-61) |
| `30` | Credit transfer | `account_id` (BR-61) |
| `59` | SEPA direct debit | `mandate_reference` (PEPPOL-EN16931-R061) |
| `49` | Direct debit | `mandate_reference` (PEPPOL-EN16931-R061) |
| `48` | Bank card | |
| `54` | Credit card | |
| `55` | Debit card | |
| `10` | In cash | |
| `31` | Debit transfer | |
| `42` | Payment to bank account | |
| `57` | Standing agreement | |
| `97` | Clearing between partners | |
| `1` | Instrument not defined | |
| `ZZZ` | Mutually defined | |

### VAT Exemption Reasons

| Code | Name | With category |
|------|------|---------------|
| `VATEX-EU-AE` | Reverse charge | AE |
| `VATEX-EU-IC` | Intra-community supply | K |
| `VATEX-EU-G` | Export outside the EU | G |
| `VATEX-EU-O` | Not subject to VAT | O |
| `VATEX-EU-132` | Exempt based on article 132 of Council Directive 2006/112/EC | E |
| `VATEX-EU-143` | Exempt based on article 143 of Council Directive 2006/112/EC | E |
| `VATEX-EU-148` | Exempt based on article 148 of Council Directive 2006/112/EC | E |
| `VATEX-EU-151` | Exempt based on article 151 of Council Directive 2006/112/EC | E |
| `VATEX-EU-309` | Exempt based on article 309 of Council Directive 2006/112/EC | E |
| `VATEX-EU-79-C` | Exempt based on article 79, point c of Council Directive 2006/112/EC | E |
| `VATEX-EU-D` | Travel agents VAT scheme. | E |
| `VATEX-EU-F`, `-I`, `-J` | Intra-Community acquisition of second hand goods, of works of art, of collectors items and antiques | E |

The category a code goes with is the one the code's name describes; the Schematron checks the list only, not the pairing. The names of `VATEX-EU-D` and `VATEX-EU-F` are those of the EN 16931 list; the VATEX list names D for second hand means of transport and F without "Intra-Community acquisition". The European Commission notes the mismatch in the code lists and has postponed its correction.

### Allowance and Charge Reasons

| Allowance (UNTDID 5189) | Name | Charge (UNTDID 7161) | Name |
|-------------------------|------|----------------------|------|
| `95` | Discount | `FC` | Freight service |
| `100` | Special rebate | `SAA` | Shipping and handling |
| `102` | Fixed long term | `PC` | Packing |
| `103` | Temporary | `ABL` | Additional packaging |
| `104` | Standard | `LA` | Labelling |
| `105` | Yearly turnover | `FI` | Financing |
| `64` | Special agreement | `ADR` | Other services |
| `65` | Production error discount | `AEO` | Collection and recycling |
| `66` | New outlet discount | `AA` | Advertising |
| `67` | Sample discount | `AAA` | Telecommunication |
| `68` | End-of-range discount | `ABK` | Miscellaneous |
| `88` | Material surcharge/deduction | `ZZZ` | Mutually defined |

An allowance reason code is refused for a charge and the other way round: they are two lists (BR-CL-19, BR-CL-20).

### Units

| Code | Name | Code | Name |
|------|------|------|------|
| `C62` | one | `KGM` | kilogram |
| `H87` | piece | `TNE` | tonne (metric ton) |
| `XPP` | Piece | `MTR` | metre |
| `EA` | each | `KMT` | kilometre |
| `SET` | set | `MTK` | square metre |
| `LS` | lump sum | `MTQ` | cubic metre |
| `MIN` | minute [unit of time] | `LTR` | litre |
| `HUR` | hour | `KWH` | kilowatt hour |
| `DAY` | day | `WEE` | week |
| `MON` | month | `ANN` | year |

"Stk", "Std" or "pcs" are no unit codes; the list has 2,162.

## Rules by Specification

Some rules have another level depending on the specification identifier (BT-24). KoSIT's validator for XRechnung lowers some rules of CEN, and the XRechnung extension takes codes no CEN code list has. The rules of Peppol are fatal for an XRechnung only. `Outgoing` follows the validator of the identifier, as `Zugpferd::Specification` states it:

| Rule | `EN16931`, `ZUGFERD_*`, `PEPPOL_BILLING_3_0`, any other | `XRECHNUNG_3_0` | `XRECHNUNG_3_0_EXTENSION` |
|------|------------------------------------------------------|-----------------|---------------------------|
| Unit code (BR-CL-23, BT-130) | fatal | warning | warning |
| Schemes of identifiers and electronic addresses (BR-CL-10, BR-CL-11, BR-CL-25) and MIME code (BR-CL-24) | fatal | fatal | the codes of CEN and those of its own lists, e.g. `XR01` to `XR03`, else fatal (BR-DEX-01, BR-DEX-04, BR-DEX-05, BR-DEX-07) |
| PEPPOL-EN16931-R005, R040 to R042, R055, R061, R110, R111, R121 | warning | fatal | fatal |
| PEPPOL-EN16931-R120 | warning | warning | warning |

The levels of the XRechnung identifiers are generated by `bin/generate-specifications` from KoSIT's validator configuration for XRechnung (release 2026-01-31, the one built on the vendored CEN and XRechnung Schematrons) and the XRechnung Schematron. Any other identifier is validated with the CEN Schematron alone. Peppol BIS Billing has rules of its own, which `Outgoing` does not check; validate a Peppol invoice against them.

A fatal rule raises `BusinessRuleError` where the document is created. The others are in `warnings`.

### warnings

```ruby
document.warnings.each do |warning|
  Rails.logger.warn(warning.message)  # "warning: BT-131: line 1: the line net amount is ... (PEPPOL-EN16931-R120), got \"900.0\""
end
```

`BillingDocument#warnings` returns the rules the document breaks that its validator reports but accepts, each an `Outgoing::Finding`. The document does not log them: show them before sending, log them or refuse the document, as your application needs. Each value that has such rules returns its own with `#findings`, before the document decides them.

| Attribute | Type | Description |
|-----------|------|-------------|
| `rule` | `String` | The rule, e.g. `"PEPPOL-EN16931-R120"`; for a code, the XRechnung rule where it takes the place of the CEN one |
| `business_term` | `String` | e.g. `"BT-131"` |
| `requirement` | `String` | What the rule requires, naming the line, allowance or supporting document |
| `value` | `String, nil` | The value as given, if the rule is about one |
| `level` | `Symbol` | `:warning` or `:information` |

## Rules of the Document

`BillingDocument` checks the rules that need several of its values, where it is created (`Zugpferd::Outgoing::DocumentRules`). Each is written as the UBL and the CII Schematron test it:

| Rule | What it requires |
|------|------------------|
| BR-S-02 to 04, BR-Z-02 to 04, BR-E-02 to 04, BR-AF-02 to 04, BR-AG-02 to 04 | For S, Z, E, L and M: the seller's VAT identifier (BT-31) or tax registration identifier (BT-32), or the VAT identifier of the seller tax representative (BT-63) |
| BR-AE-02 to 04 | For AE: as for S, and the buyer's VAT identifier (BT-48) or legal registration identifier (BT-47) |
| BR-IC-02 to 04 | For K: the seller's VAT identifier or that of the tax representative, and the buyer's VAT identifier; a tax registration identifier does not count |
| BR-G-02 to 04 | For G: the seller's VAT identifier or that of the tax representative |
| BR-O-02 to 04 | For O: no VAT identifier of the seller, the tax representative or the buyer |
| BR-O-11 to 14 | O stands alone: no other category at a line, an allowance or a charge |
| BR-IC-11, BR-IC-12 | For K: the actual delivery date or the invoicing period, and a deliver to address |
| BR-CO-25 | An amount due above 0 needs the due date (BT-9) or payment terms (BT-20) |
| BR-17 | The payee differs from the seller |
| BR-53, PEPPOL-EN16931-R005, R055 | A VAT accounting currency (BT-6) comes with the VAT total in it (BT-111), differs from the invoice currency, and BT-111 has the sign of the VAT total (BT-110). BT-111 without BT-6 is refused too: the writers would drop it |
| PEPPOL-EN16931-R110, R111 | A line period lies inside the invoicing period |

The identifier rules name where the category is given: x-02 for a line, x-03 for an allowance, x-04 for a charge.

## Amount and UnitPrice

`Zugpferd::Outgoing::Amount.coerce(business_term, value)` takes a value as the models do and refuses more than two decimals, with the BR-DEC rule of the business term. `Zugpferd::Outgoing::UnitPrice.coerce("BT-146", value)` takes any number of decimals and refuses a negative price (BR-27). The classes above use them; "amount" and "unit price" in the tables mean these rules.
