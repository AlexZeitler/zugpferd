---
outline: deep
---

# UBL Reader / Writer

Read and write documents in UBL 2.1 (OASIS) format, as used by XRechnung, ZUGFeRD and PEPPOL BIS. Supports both `<Invoice>` and `<CreditNote>` documents.

## Reader

```ruby
reader = Zugpferd::UBL::Reader.new
invoice = reader.read(xml_string)
invoice = reader.read(nokogiri_document)  # parsed with your own options
```

### `read(xml) → BillingDocument`

Reads a UBL 2.1 Invoice or Credit Note, given as an XML string or a parsed `Nokogiri::XML::Document`, and returns the appropriate model class. Credit Notes (`<CreditNote>` root element) return a `Zugpferd::Model::CreditNote`. For an `<Invoice>`, the type code decides as in `Zugpferd::Model::DocumentTypes`: `CorrectedInvoice` for 384, `CreditNote` for a credit note code such as 81, `Invoice` for 380 and unknown codes.

**Parameters:**
- `xml` (`String`, `IO`, `Pathname` or `Nokogiri::XML::Document`) — Valid UBL 2.1 Invoice or Credit Note XML, or a document parsed from it. A document is read as it is, without parsing it again or changing it, so you choose the parse options, e.g. `HUGE` for an embedded attachment above 10 MB. Any other input, such as a String, an open file or the `Pathname` of a file, is handed to Nokogiri and parsed strictly with the default limits of libxml2

**Returns:** `Zugpferd::Model::Invoice`, `Zugpferd::Model::CreditNote`, or other `BillingDocument` subtype

**Raises:**
- `Nokogiri::XML::SyntaxError` if `xml` is not a document and is not well-formed XML
- `ArgumentError` if `xml` is a document without a root element, or an HTML document (`Nokogiri::HTML4::Document`, `Nokogiri::HTML5::Document`)
- `Zugpferd::DoctypeError` if `xml` has a document type declaration
- `Zugpferd::InvalidValueError` if a decimal is not an `xsd:decimal` (for example `1e3`, `1_000` or `NaN`) or has more than 30 digits, if a date is not an `xsd:date` (`YYYY-MM-DD`, optionally with a time zone), or if a charge indicator is not an `xsd:boolean`

It checks no business rule, a missing value is `nil`. `reader.unread` lists the elements the last `read` took no value from. See [Reading Documents](/guide/reading).

## Writer

```ruby
writer = Zugpferd::UBL::Writer.new
xml_string = writer.write(invoice)
```

`Writer.new(strict: true)` raises `Zugpferd::StrictError` for the amounts with more than two decimals and the codes that are not in their code list instead of writing them, see [Strict Mode](/guide/writing#strict-mode).

### `write(invoice) → String`

Serializes a billing document to UBL 2.1 XML. When `type_code` is a credit note code (`381`, and `81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458`, `532`), the writer generates a `<CreditNote>` document. All other type codes produce an `<Invoice>` document.

**Parameters:**
- `invoice` (`Zugpferd::Model::BillingDocument`, or a [`Zugpferd::Builder::BillingDocument`](/api/builder)) — The document to serialize

**Returns:** `String` — UTF-8 encoded XML

**Raises:**
- `Zugpferd::UnwritableValueError` if a credit note has a due date (BT-9) but no payment instructions (BG-16), if the payment account name (BT-85) or the payment service provider identifier (BT-86) comes without the payment account identifier (BT-84), or if a seller identifier (BT-29) or the payee identifier (BT-60) has the scheme `SEPA`, see [Data the Writers Refuse](/guide/writing#data-the-writers-refuse)
- `Zugpferd::StrictError` with `strict: true`, if an amount has more than two decimals or a code is not in its code list; it holds every such value, see [Strict Mode](/guide/writing#strict-mode)

## Credit Note Support

Credit Notes (a credit note `type_code`, usually `"381"`) use a different UBL structure:

| Element | Invoice | Credit Note |
|---------|---------|-------------|
| Root element | `<Invoice>` | `<CreditNote>` |
| Namespace | `...Invoice-2` | `...CreditNote-2` |
| Type code element | `cbc:InvoiceTypeCode` | `cbc:CreditNoteTypeCode` |
| Line element | `cac:InvoiceLine` | `cac:CreditNoteLine` |
| Quantity element | `cbc:InvoicedQuantity` | `cbc:CreditedQuantity` |

Everything else (parties, totals, tax, payment, allowances/charges) is identical.

```ruby
# Writing a credit note
credit_note = Zugpferd::Model::CreditNote.new(
  number: "CN-001",
  issue_date: Date.today,
)
xml = Zugpferd::UBL::Writer.new.write(credit_note)
# => <CreditNote xmlns="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2" ...>
```

## UBL Namespaces

**Invoice** (`type_code` that is not a credit note code):

| Prefix | URI |
|--------|-----|
| (default) | `urn:oasis:names:specification:ubl:schema:xsd:Invoice-2` |
| `cac` | `urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2` |
| `cbc` | `urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2` |

**Credit Note** (credit note `type_code`, usually `"381"`):

| Prefix | URI |
|--------|-----|
| (default) | `urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2` |
| `cac` | `urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2` |
| `cbc` | `urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2` |

## UBL-Specific Notes

- Dates are formatted as ISO 8601 (`YYYY-MM-DD`)
- The creditor reference identifier (BT-90, `DirectDebit#creditor_reference_id`) is mapped to `cac:PartyIdentification/cbc:ID[@schemeID='SEPA']` on the payee party if there is one, else on the seller party (BR-CL-10, UBL-SR-29). The reader reads it from either and leaves it out of the seller and payee identifiers (BT-29, BT-60), and the writer raises for a seller or payee identifier with the scheme `SEPA`, as a recipient would read it as BT-90
- Each seller identifier (BT-29) is a `cac:PartyIdentification`, its scheme (BT-29-1) the `schemeID`
- `cac:CardAccount/cbc:NetworkID` is required by the UBL schema; when converting from CII (which lacks this field), it defaults to `"mapped-from-cii"`
