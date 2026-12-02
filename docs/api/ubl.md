---
outline: deep
---

# UBL Reader / Writer

Read and write documents in UBL 2.1 (OASIS) format, as used by XRechnung, ZUGFeRD and PEPPOL BIS. Supports both `<Invoice>` and `<CreditNote>` documents.

## Reader

```ruby
reader = Zugpferd::UBL::Reader.new
invoice = reader.read(xml_string)
```

### `read(xml_string) → BillingDocument`

Parses a UBL 2.1 Invoice or Credit Note XML string and returns the appropriate model class. Credit Notes (`<CreditNote>` root element) return a `Zugpferd::Model::CreditNote`. For an `<Invoice>`, the type code decides as in `Zugpferd::Model::DocumentTypes`: `CorrectedInvoice` for 384, `CreditNote` for a credit note code such as 81, `Invoice` for 380 and unknown codes.

**Parameters:**
- `xml_string` (`String`) — Valid UBL 2.1 Invoice or Credit Note XML

**Returns:** `Zugpferd::Model::Invoice`, `Zugpferd::Model::CreditNote`, or other `BillingDocument` subtype

**Raises:**
- `Nokogiri::XML::SyntaxError` if the XML is malformed
- `Zugpferd::InvalidValueError` if a decimal is not an `xsd:decimal` (for example `1e3`, `1_000` or `NaN`) or has more than 30 digits, if a date is not an `xsd:date` (`YYYY-MM-DD`, optionally with a time zone), or if a charge indicator is not an `xsd:boolean`
- `Zugpferd::MissingValueError` if a mandatory amount, quantity or charge indicator is missing

## Writer

```ruby
writer = Zugpferd::UBL::Writer.new
xml_string = writer.write(invoice)
```

### `write(invoice) → String`

Serializes a billing document to UBL 2.1 XML. When `type_code` is a credit note code (`381`, and `81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458`, `532`), the writer generates a `<CreditNote>` document. All other type codes produce an `<Invoice>` document.

**Parameters:**
- `invoice` (`Zugpferd::Model::BillingDocument`) — The document to serialize

**Returns:** `String` — UTF-8 encoded XML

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
- The creditor reference identifier (BT-90) is mapped to `cac:PartyIdentification/cbc:ID[@schemeID='SEPA']` on the seller party
- `cac:CardAccount/cbc:NetworkID` is required by the UBL schema; when converting from CII (which lacks this field), it defaults to `"mapped-from-cii"`
