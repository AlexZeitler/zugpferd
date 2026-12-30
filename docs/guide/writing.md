---
outline: deep
---

# Writing Documents

Build an XRechnung or ZUGFeRD billing document from scratch using the data model and write it to UBL or CII XML.

## Building an Invoice

```ruby
require "zugpferd"
require "bigdecimal"

invoice = Zugpferd::Model::Invoice.new(
  number: "INV-2024-001",
  issue_date: Date.new(2024, 1, 15),
  currency_code: "EUR"
)

invoice.buyer_reference = "BUYER-REF-123"
invoice.customization_id = "urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0"
invoice.profile_id = "urn:fdc:peppol.eu:2017:poacc:billing:01:1.0"

# Seller
invoice.seller = Zugpferd::Model::Seller.new(name: "Seller GmbH")
invoice.seller.vat_identifier = "DE123456789"
invoice.seller.electronic_address = Zugpferd::Model::Identifier.new(value: "seller@example.com", scheme: "EM")
invoice.seller.postal_address = Zugpferd::Model::SellerAddress.new(
  country_code: "DE",
  city_name: "Frankfurt am Main",
  postal_zone: "60311",
  street_name: "Hauptstr. 1"
)

# Buyer
invoice.buyer = Zugpferd::Model::Buyer.new(name: "Buyer AG")
invoice.buyer.electronic_address = Zugpferd::Model::Identifier.new(value: "buyer@example.com", scheme: "EM")
invoice.buyer.postal_address = Zugpferd::Model::BuyerAddress.new(
  country_code: "DE",
  city_name: "Munich",
  postal_zone: "80331"
)

# Line item
line = Zugpferd::Model::LineItem.new(
  id: "1",
  invoiced_quantity: "10",
  unit_code: "C62",
  line_extension_amount: "1000.00"
)
line.item = Zugpferd::Model::Item.new(
  name: "Consulting Services",
  tax_category: "S",
  tax_percent: BigDecimal("19")
)
line.price = Zugpferd::Model::Price.new(amount: "100.00")
invoice.line_items << line

# Tax breakdown
invoice.tax_breakdown = Zugpferd::Model::TaxBreakdown.new(
  tax_amount: "190.00"
)
invoice.tax_breakdown.subtotals << Zugpferd::Model::TaxSubtotal.new(
  taxable_amount: "1000.00",
  tax_amount: "190.00",
  category_code: "S",
  percent: BigDecimal("19")
)

# Monetary totals
invoice.monetary_totals = Zugpferd::Model::MonetaryTotals.new(
  line_extension_amount: "1000.00",
  tax_exclusive_amount: "1000.00",
  tax_inclusive_amount: "1190.00",
  payable_amount: "1190.00"
)

# Payment
invoice.payment_instructions = Zugpferd::Model::PaymentInstructions.new(
  payment_means_code: "58",
  credit_transfers: [Zugpferd::Model::CreditTransfer.new(account_id: "DE89370400440532013000")]
)

# Payment terms (BT-20), also for an invoice without payment instructions
invoice.payment_terms = "Zahlbar innerhalb von 14 Tagen"
```

## Discounts and Surcharges on a Line

A line carries its allowances (BG-27) and charges (BG-28). Pass the line total (BT-131) with them already applied; the writers do not calculate it. For 10 pieces at 100.00 with 10 % off:

```ruby
line.line_extension_amount = "900.00"
line.allowance_charges << Zugpferd::Model::LineAllowanceCharge.new(
  charge_indicator: false,   # true for a surcharge
  amount: "100.00",
  base_amount: "1000.00",
  multiplier_factor: "10",
  reason_code: "95",
  reason: "Discount"
)
```

The VAT breakdown and the document totals must then be based on 900.00 as well. A discount on the whole invoice belongs in `invoice.allowance_charges` (`AllowanceCharge`, BG-20).

## Document Types

Each document type has its own class with a default `type_code`:

```ruby
# Commercial Invoice (type_code: "380")
invoice = Zugpferd::Model::Invoice.new(number: "INV-001", issue_date: Date.today)

# Credit Note (type_code: "381") — UBL writer generates <CreditNote> root element
credit_note = Zugpferd::Model::CreditNote.new(number: "CN-001", issue_date: Date.today)

# Corrected Invoice (type_code: "384")
corrected = Zugpferd::Model::CorrectedInvoice.new(number: "CORR-001", issue_date: Date.today)

# Self-billed Invoice (type_code: "389")
self_billed = Zugpferd::Model::SelfBilledInvoice.new(number: "SB-001", issue_date: Date.today)

# Partial Invoice (type_code: "326")
partial = Zugpferd::Model::PartialInvoice.new(number: "P-001", issue_date: Date.today)

# Prepayment Invoice (type_code: "386")
prepayment = Zugpferd::Model::PrepaymentInvoice.new(number: "PRE-001", issue_date: Date.today)
```

| Class | Code | Description |
|-------|------|-------------|
| `Invoice` | `380` | Commercial Invoice |
| `CreditNote` | `381` | Credit Note |
| `CorrectedInvoice` | `384` | Corrected Invoice |
| `SelfBilledInvoice` | `389` | Self-billed Invoice |
| `PartialInvoice` | `326` | Partial Invoice |
| `PrepaymentInvoice` | `386` | Prepayment Invoice |

`CreditNote` also takes the other credit note codes that EN 16931 allows: `81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458` and `532`. The UBL writer chooses `<CreditNote>` by the type code, so a credit note with `type_code: "396"` is written as `<CreditNote>` as well. XRechnung recommends `381` only (BR-DE-17, a warning).

## Writing to UBL

```ruby
xml = Zugpferd::UBL::Writer.new.write(document)
File.write("output_ubl.xml", xml)
```

## Writing to CII

```ruby
xml = Zugpferd::CII::Writer.new.write(document)
File.write("output_cii.xml", xml)
```

## Outgoing Documents

Use `Zugpferd::Outgoing` for an invoice or credit note you issue, and `Zugpferd::Model` for a document a reader returned, e.g. to convert it from CII to UBL.

`Zugpferd::Outgoing::BillingDocument` builds the document from its lines, allowances and charges, and derives what follows from them: the totals (BT-106 to BT-115) and the VAT breakdown (BG-23). Each of these values then has one source and cannot contradict the values it follows from. Every value is of a class of `Outgoing`, none of `Model`, and wrong data raises `Zugpferd::BusinessRuleError` where it is given, before anything is written, with the rule it breaks.

```ruby
document = Zugpferd::Outgoing::BillingDocument.build(
  number: "RE-2024-001", issue_date: Date.today,
  specification_identifier: Zugpferd::Outgoing::BillingDocument::XRECHNUNG_3_0
) do |invoice|
  invoice.due_date = Date.today + 14
  invoice.payment_terms = "Payable within 14 days"

  invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
    seller.electronic_address(value: "billing@seller.example", scheme: "EM")
    seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
    seller.contact(name: "Max Mustermann", email: "billing@seller.example")
  end
  invoice.buyer(name: "Buyer AG") do |buyer|
    buyer.postal_address(country_code: "DE", city_name: "Munich", postal_zone: "80331")
  end

  standard = Zugpferd::Outgoing::VatCategory.standard(19)
  invoice.line(id: "1", quantity: 10, unit_code: "HUR", net_amount: "1000.00", net_price: "100.00",
               item_name: "Consulting Services", vat_category: standard) do |line|
    line.period(start_date: Date.new(2024, 6, 1), end_date: Date.new(2024, 6, 30))
  end
  invoice.allowance(amount: "50.00", vat_category: standard, reason: "Discount")

  invoice.payment_instructions(payment_means_code: "58", account_id: "DE89370400440532013000")
end

document.total_without_vat  # => BigDecimal("950")
document.vat_total          # => BigDecimal("180.5")
document.amount_due         # => BigDecimal("1130.5")

xml = Zugpferd::UBL::Writer.new.write(document)
```

The writers take the outgoing document as it is. The blocks follow the structure of the invoice: a party holds its address, contact and identifiers, a line its allowances, charges and period. Each value is checked where it is given, so a wrong one fails at that line of the block, a party when its block ends. `BillingDocument.new` builds the same document from keyword arguments, e.g. from lines mapped out of an order:

```ruby
lines = order.items.map do |order_item|
  Zugpferd::Outgoing::Line.new(id: order_item.position, quantity: order_item.quantity, unit_code: "C62",
                               net_amount: order_item.net, net_price: order_item.price,
                               item_name: order_item.name, vat_category: standard)
end
document = Zugpferd::Outgoing::BillingDocument.new(number: "RE-2024-001", issue_date: Date.today,
                                                   specification_identifier: Zugpferd::Outgoing::BillingDocument::XRECHNUNG_3_0,
                                                   seller: seller, buyer: buyer, lines: lines)
```

A VAT category is best given by its name, which says what the code means: `VatCategory.standard(19)`, `.zero_rated`, `.exempt(reason_code: "VATEX-EU-132")`, `.reverse_charge(reason: "Reverse charge")`, `.intra_community(...)`, `.export(...)`, `.not_subject(reason: "Not subject to VAT")`, `.canary_islands(7)` and `.ceuta_and_melilla(4)`. `VatCategory.new(code: "S", rate: 19)` is the same as `VatCategory.standard(19)`. B (split payment) is refused: BR-B-01 allows it in domestic Italian invoices only, which `Outgoing` does not support.

What each value guards:

| Value | Rule | Example it refuses |
|-------|------|--------------------|
| Every amount | At most two decimals (BR-DEC-01 to BR-DEC-28) | A line net amount of `3.335 * 3`, which is `10.005` |
| Net price (BT-146) | 0 or more, any number of decimals (BR-27) | A discount written as a negative price |
| Line net amount (BT-131) | At most 0.02 from quantity × price + charges − allowances (PEPPOL-EN16931-R120) | 10 pieces at 100.00 with a net amount of 900.00 and no allowance |
| Price base quantity (BT-149) | Above 0 (PEPPOL-EN16931-R121) | A base quantity of 0 |
| `AllowanceCharge`, `LineAllowanceCharge` | A reason or a reason code (BR-33, BR-38, BR-42, BR-44); base amount and percentage together and fitting the amount (PEPPOL-EN16931-R040 to R042) | 10 % of 100.00 as 11.00 |
| `VatCategory` | Rate and exemption reason as the code requires (x-05 to x-07, x-10 of S, Z, E, AE, K, G, O, L, M); no B (BR-B-01) | S with 0 %, E without an exemption reason, O with a rate |
| `Seller` | A name, a postal address and a seller identifier, legal registration identifier or VAT identifier (BR-06, BR-08, BR-CO-26) | A seller with only a tax number (BT-32) |
| `Buyer` | A name and a postal address (BR-07, BR-10) | A buyer name of `""` |
| `SellerAddress`, `BuyerAddress`, `DeliverToAddress` | A country code (BR-09, BR-11, BR-57) | An address without a country code |
| `PaymentInstructions` | BT-85 and BT-86 with BT-84 (BR-50), BT-88 with BT-87; the account for a credit transfer (BR-61), the mandate reference for a direct debit (PEPPOL-EN16931-R061) | An account name without the account, code 58 without an account |
| `Payee`, `SellerTaxRepresentative` | A name (BR-17, BR-18), the representative a VAT identifier and a postal address with a country code (BR-56, BR-19, BR-20) | A tax representative without a VAT identifier |
| `InvoicingPeriod`, `InvoiceLinePeriod` | A start, an end or both (BR-CO-19, BR-CO-20), the end not before the start (BR-29, BR-30) | An invoicing period ending before it starts |
| `BillingDocument` | The number and issue date, and a specification identifier, type code and currency code that are not set to nil (BR-01 to BR-05); at least one line (BR-16); one exemption reason per category and rate (x-01); a given VAT amount within BR-CO-17; the rules that need several values, such as the VAT identifiers each VAT category requires (see [Rules of the Document](/api/outgoing#rules-of-the-document)) | A reverse charge invoice (AE) without the buyer's VAT identifier |

Some of these rules have a level that depends on the specification identifier (BT-24): the rules of Peppol (R040 to R042, R061, R121) are fatal for an XRechnung and warnings otherwise, a unit code outside BR-CL-23 is fatal in an EN 16931 invoice and a warning in an XRechnung, and a line net amount off from quantity × price (R120) is a warning everywhere. They raise when the document is created, not where the value is given, and what is not fatal is in `document.warnings`. See [Rules by Specification](/api/outgoing#rules-by-specification).

```ruby
begin
  Zugpferd::Outgoing::VatCategory.standard(0)
rescue Zugpferd::BusinessRuleError => e
  e.message       # => "BT-152/BT-96/BT-103: VAT category S has a rate above 0 (BR-S-05, BR-S-06, BR-S-07), got \"0.0\""
  e.rules         # => ["BR-S-05", "BR-S-06", "BR-S-07"]
  e.business_term # => "BT-152/BT-96/BT-103"
end
```

What the document derives, and what stays yours:

- The totals: BT-106 is the sum of the line net amounts, BT-107 and BT-108 the sums of the allowances and charges, BT-109, BT-112 and BT-115 follow from them (BR-CO-10 to BR-CO-16). You give the paid amount (BT-113) and the rounding amount (BT-114).
- The VAT breakdown: one entry per category and rate, the taxable amount (BT-116) as the sum of lines, charges and allowances of the category, the VAT amount (BT-117) as the taxable amount times the rate, rounded to two decimals half up (BR-CO-17). The rate of O is written as 0 in the breakdown, as XRechnung requires (BR-DE-14).
- If your ERP rounds the VAT per line, give its amount per category with `invoice.vat_amount(standard, "190.03")` (or `vat_amounts:` of `BillingDocument.new`). It may differ from the taxable amount times the rate by less than 1.00 (BR-CO-17), and is 0 for a category at 0 % or without a rate.
- The line net amount (BT-131) is yours: quantity times price, plus charges and minus allowances, has to be rounded, and how is your decision. It should lie at most 0.02 from the unrounded value (PEPPOL-EN16931-R120); otherwise it is a warning.
- Every amount is in the invoice currency (BT-5). The unit of the price base quantity (BT-150) is the unit of the line (BT-130).

`Outgoing` refuses what the validator of the specification identifier rejects, and no more: for an XRechnung that is what KoSIT validates, rules of Peppol included; for any other identifier, the CEN Schematron. It does not check the rules a CIUS such as XRechnung adds on top, e.g. the buyer reference (BR-DE-15). Validate against the specification you send, see [Validation](/guide/validation) and [Specification Identifier](/api/outgoing#specification-identifier).

## Data the Writers Refuse

A writer raises `Zugpferd::UnwritableValueError`, a `Zugpferd::Error`, and writes no XML if one of these values would be lost. The XML without it would still be valid, so nobody would notice:

| Value | Raised by | Ways out |
|-------|-----------|----------|
| More than one preceding invoice (BG-3) | CII writer | Keep one and name the others in the note (BT-22), or write UBL |
| Due date (BT-9) of a credit note without payment instructions (BG-16) | UBL writer | Add payment instructions with a payment means code (BT-81), or write CII |
| Payment account name (BT-85) or payment service provider identifier (BT-86) without the payment account identifier (BT-84) | Both | Add BT-84, or leave BT-85 and BT-86 out |
| Payment card holder name (BT-88) without the payment card primary account number (BT-87) | Both | Add BT-87, or leave BT-88 out |
| A VAT breakdown entry (BG-23) or a document level allowance or charge (BG-20/BG-21) whose `currency_code` is not the invoice currency (BT-5): CII has no place for its currency | CII writer | Convert the amount to BT-5, or write UBL |
| A seller identifier (BT-29) or payee identifier (BT-60) with the scheme `SEPA`: UBL writes the bank assigned creditor identifier (BT-90) there, and a recipient would read it as such | UBL writer | Set the creditor identifier as `creditor_reference_id` of the direct debit (BG-19), or write CII |
| Value added tax point date (BT-7) or its code (BT-8) without a VAT breakdown entry (BG-23): CII writes them there | CII writer | Add the VAT breakdown, which EN 16931 requires (BR-CO-18), or write UBL |
| Item price discount (BT-147) without the gross price (BT-148): CII writes it within the gross price | CII writer | Add the gross price, the net price (BT-146) plus the discount, or write UBL |

The error has the parts of its message as attributes:

```ruby
begin
  xml = Zugpferd::CII::Writer.new.write(document)
rescue Zugpferd::UnwritableValueError => e
  e.message       # => "Cannot write BG-3 to CII: CII has a place for one preceding invoice, and the document has 2. Either keep one and name the others in the note (BT-22), or write UBL"
  e.business_term # => "BG-3"
  e.syntax        # => "CII"
  e.limit         # => "CII has a place for one preceding invoice, and the document has 2"
  e.ways_out      # => ["keep one and name the others in the note (BT-22)", "write UBL"]
end
```

If several values would be lost, the error names the first case found.

## Characters the Writers Change

XML 1.0 does not allow every character. In every text and attribute, the writers replace a vertical tab and a form feed, the line and page break of Word, with a line feed, and remove every other character XML does not allow, e.g. a null byte or U+0002. They do so without notice.

## Decimals

The models convert every amount, price, quantity and percentage to a `BigDecimal` when it is assigned, and raise `ArgumentError` for a value that is no number. A String must be a plain decimal such as `"10.50"`, with at most 30 digits; `"1_000"`, `"1,5"` and `"1.0e-05"` are none. Any other object is taken by its `to_s`. Decimals are not rounded off.

A Float is taken with its first 15 significant digits, the ones it is exact to, so `0.1 + 0.2` becomes `0.3`. A Float that needs more is rounded to them without an error: `99999999999999.99` becomes `100000000000000`. Pass such a number as a String or a `BigDecimal`, of which every digit is kept.

## Dates

The models convert every date attribute to a `Date` when it is assigned (in the constructor and through a writer), and raise `ArgumentError` for anything else (such as `"15.06.2024"`, an `Integer`, or `nil` for a mandatory `issue_date`). Accepted are `Date`, a `String` in `YYYY-MM-DD` format (with an optional time zone), and `Time`, `DateTime`, or any object responding to `#to_date` — each taken as its calendar day in its own time zone, without converting to another zone:

```ruby
Time.new(2024, 6, 15, 0, 30, 0, "+02:00")  # written as 2024-06-15
Time.utc(2024, 6, 14, 22, 30, 0)           # the same moment, written as 2024-06-14
```

So if your timestamps are in UTC, as with the Rails default `Time.zone = "UTC"`, an invoice created shortly after midnight in Berlin gets the previous day. Convert the timestamp to the zone the date is meant in before you pass it:

```ruby
invoice.issue_date = created_at.in_time_zone("Europe/Berlin").to_date                    # Rails
invoice.issue_date = TZInfo::Timezone.get("Europe/Berlin").to_local(created_at).to_date  # tzinfo gem
```

## Amounts and Codes the Writers Refuse

A writer refuses what would make the document fail the Schematron of EN 16931 later: amounts with more than two decimals and codes that are not in their code list. It raises `Zugpferd::StrictError` and writes no XML. There is no option to write such a document, also not one a reader returned: correct the model first. A check added in a later version is a breaking change and listed as such in the CHANGELOG.

### Amounts

EN 16931 allows at most two decimals for an amount (BR-DEC-01 to BR-DEC-28). A sum of Floats or an unrounded product easily has more. A writer raises `Zugpferd::StrictError` for them, once for all such amounts of the document:

```ruby
begin
  xml = Zugpferd::UBL::Writer.new.write(document)
rescue Zugpferd::StrictError => e
  e.findings.each { |finding| puts "#{finding.business_term}: #{finding.value}" }
  # e.g. "BT-131: 10.005" and "BT-106: 10.005" for an unrounded line total
end
```

Each finding is a `Zugpferd::InvalidValueError` with the business term and the value as written. The message of the error shows the first five findings and the number of the others, e.g. `... (and 412 more, see #findings)`, so that a large invoice computed with Floats does not fill a log line; `#findings` holds them all. Checked are the amounts of the lines (BT-131), of their allowances and charges (BT-136, BT-137, BT-141, BT-142), of the document level allowances and charges (BT-92, BT-93, BT-99, BT-100), the totals (BT-106 to BT-115) and the VAT breakdown (BT-116, BT-117). No business rule limits the decimals of prices, quantities and percentages, so they are not checked. Neither are business rules such as the sums of the totals: `Zugpferd::Validation::SchematronValidator` checks those.

A writer keeps state while it writes a document, so make a new one for each document instead of sharing one between threads.

### Codes

EN 16931 takes most codes from a code list, e.g. the unit code (BT-130) from UN/ECE Recommendation 20 (BR-CL-23). A code outside its list, e.g. `Stk` instead of `C62`, is a finding of the `Zugpferd::StrictError`, with the business term and the rule, if the validator of the document's specification identifier (BT-24, `customization_id`) rejects it. KoSIT validates an XRechnung with the unit codes (BR-CL-23) and the item standard identifier scheme (BR-CL-21) as warnings, so the writer writes them; the XRechnung extension takes `XR01` to `XR03` as schemes, and the CVD profile `CVD` as the scheme of the item classification. See [Rules by Specification](/api/outgoing#rules-by-specification). The writer checks the code as it writes it, without the control characters it removes:

```ruby
document.customization_id = "urn:cen.eu:en16931:2017"
document.line_items.first.unit_code = "Stk"
Zugpferd::UBL::Writer.new.write(document)
# => Zugpferd::StrictError: BT-130 is not a valid code of BR-CL-23: "Stk"
```

These codes are checked:

| Rule | Business terms |
|------|----------------|
| BR-CL-01 | BT-3 invoice type code |
| BR-CL-03 | currency of an amount (`currencyID`), e.g. of BT-110 |
| BR-CL-04, BR-CL-05 | BT-5, BT-6 currency codes |
| BR-CL-06 | BT-8 value added tax point date code |
| BR-CL-07 | BT-18-1, BT-128-1 object identifier schemes |
| BR-CL-08 | BT-21 invoice note subject code |
| BR-CL-10 | BT-29-1, BT-46-1, BT-60-1 seller, buyer and payee identifier schemes |
| BR-CL-11 | BT-30-1, BT-47-1, BT-61-1 seller, buyer and payee legal registration identifier schemes |
| BR-CL-13 | BT-158-1 item classification identifier scheme |
| BR-CL-14 | BT-40, BT-55, BT-69, BT-80 country codes |
| BR-CL-15 | BT-159 item country of origin |
| BR-CL-16 | BT-81 payment means type code |
| BR-CL-17, BR-CL-18 | BT-95, BT-102, BT-118, BT-151 VAT category codes |
| BR-CL-19, BR-CL-20 | BT-98, BT-105, BT-140, BT-145 allowance and charge reason codes |
| BR-CL-21 | BT-157-1 item standard identifier scheme |
| BR-CL-22 | BT-121 VAT exemption reason code |
| BR-CL-23 | BT-130, BT-150 unit codes |
| BR-CL-24 | BT-125-1 attached document MIME code |
| BR-CL-25 | BT-34-1, BT-49-1 electronic address schemes |
| BR-CL-26 | BT-71-1 deliver to location identifier scheme |

The lists come from the CEN Schematron of the version that `bin/setup-schemas` downloads, for UBL and CII each, as they can differ. They are the lists of that version, not of the version a recipient validates with: a code that a newer list adds is refused, and one that a newer list removes is written.

## Format Conversion

Convert between UBL and CII by reading one format and writing the other:

```ruby
# CII to UBL
doc = Zugpferd::CII::Reader.new.read(cii_xml)
ubl_xml = Zugpferd::UBL::Writer.new.write(doc)

# UBL to CII
doc = Zugpferd::UBL::Reader.new.read(ubl_xml)
cii_xml = Zugpferd::CII::Writer.new.write(doc)
```

A document that is valid in one format can hold a value the other has no place for. The writer then raises, see [Data the Writers Refuse](#data-the-writers-refuse).
