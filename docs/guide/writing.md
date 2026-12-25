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
  account_id: "DE89370400440532013000"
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

## Data the Writers Refuse

A writer raises `Zugpferd::UnwritableValueError`, a `Zugpferd::Error`, and writes no XML if one of these values would be lost. The XML without it would still be valid, so nobody would notice:

| Value | Raised by | Ways out |
|-------|-----------|----------|
| More than one preceding invoice (BG-3) | CII writer | Keep one and name the others in the note (BT-22), or write UBL |
| Due date (BT-9) of a credit note without payment instructions (BG-16) | UBL writer | Add payment instructions with a payment means code (BT-81), or write CII |
| Payment account name (BT-85) or payment service provider identifier (BT-86) without the payment account identifier (BT-84) | Both | Add BT-84, or leave BT-85 and BT-86 out |
| Payment card holder name (BT-88) without the payment card primary account number (BT-87) | Both | Add BT-87, or leave BT-88 out |
| A VAT breakdown entry (BG-23) or a document level allowance or charge (BG-20/BG-21) whose `currency_code` is not the invoice currency (BT-5): CII has no place for its currency | CII writer | Convert the amount to BT-5, or write UBL |
| A seller identifier (BT-29) with the scheme `SEPA`: UBL writes the bank assigned creditor identifier (BT-90) there, and a recipient would read it as such | UBL writer | Set the creditor identifier as `creditor_reference_id` of the payment instructions (BG-16), or write CII |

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

## Strict Mode

With `strict: true` a writer refuses what it would otherwise write so that the document fails the Schematron later. Today that is amounts with more than two decimals and codes that are not in their code list. A check added to strict mode in a later version is a breaking change and listed as such in the CHANGELOG. Data the target syntax cannot carry is refused with or without `strict`.

### Amounts

EN 16931 allows at most two decimals for an amount (BR-DEC-01 to BR-DEC-28). A sum of Floats or an unrounded product easily has more, and the writers write what they get. With `strict: true` a writer raises `Zugpferd::StrictError` instead, once for all such amounts of the document:

```ruby
begin
  xml = Zugpferd::UBL::Writer.new(strict: true).write(document)
rescue Zugpferd::StrictError => e
  e.findings.each { |finding| puts "#{finding.business_term}: #{finding.value}" }
  # e.g. "BT-131: 10.005" and "BT-106: 10.005" for an unrounded line total
end
```

Each finding is a `Zugpferd::InvalidValueError` with the business term and the value as written. The message of the error shows the first five findings and the number of the others, e.g. `... (and 412 more, see #findings)`, so that a large invoice computed with Floats does not fill a log line; `#findings` holds them all. Checked are the amounts of the lines (BT-131), of their allowances and charges (BT-136, BT-137, BT-141, BT-142), of the document level allowances and charges (BT-92, BT-93, BT-99, BT-100), the totals (BT-106 to BT-115) and the VAT breakdown (BT-116, BT-117). No business rule limits the decimals of prices, quantities and percentages, so they are not checked. Neither are business rules such as the sums of the totals: `Zugpferd::Validation::SchematronValidator` checks those.

To write every document of your app strictly, create its writers in one place:

```ruby
module InvoiceXml
  # A writer keeps state while it writes a document, so make a new one for
  # each document instead of sharing one between threads.
  def self.writer = Zugpferd::UBL::Writer.new(strict: true)
end

xml = InvoiceXml.writer.write(document)
```

### Codes

EN 16931 takes most codes from a code list, e.g. the unit code (BT-130) from UN/ECE Recommendation 20 (BR-CL-23). The writers write any code they get, e.g. `Stk` instead of `C62`, and only a Schematron validator would reject it. With `strict: true` each such code is a finding of the `Zugpferd::StrictError`, with the business term and the rule:

```ruby
document.line_items.first.unit_code = "Stk"
Zugpferd::UBL::Writer.new(strict: true).write(document)
# => Zugpferd::StrictError: BT-130 is not a valid code of BR-CL-23: "Stk"
```

These codes are checked:

| Rule | Business terms |
|------|----------------|
| BR-CL-01 | BT-3 invoice type code |
| BR-CL-03 | currency of an amount (`currencyID`), e.g. of BT-110 |
| BR-CL-04, BR-CL-05 | BT-5, BT-6 currency codes |
| BR-CL-07 | BT-128-1 invoice line object identifier scheme |
| BR-CL-10 | BT-29-1, BT-46-1 seller and buyer identifier schemes |
| BR-CL-14 | BT-40, BT-55, BT-80 country codes |
| BR-CL-16 | BT-81 payment means type code |
| BR-CL-17, BR-CL-18 | BT-95, BT-102, BT-118, BT-151 VAT category codes |
| BR-CL-19, BR-CL-20 | BT-98, BT-105, BT-140, BT-145 allowance and charge reason codes |
| BR-CL-22 | BT-121 VAT exemption reason code |
| BR-CL-23 | BT-130, BT-150 unit codes |
| BR-CL-24 | BT-125-1 attached document MIME code |
| BR-CL-25 | BT-34-1, BT-49-1 electronic address schemes |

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
