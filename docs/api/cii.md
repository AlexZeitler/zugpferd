---
outline: deep
---

# CII Reader / Writer

Read and write documents in UN/CEFACT Cross-Industry Invoice (CII) format, as used by ZUGFeRD and XRechnung.

## Reader

```ruby
reader = Zugpferd::CII::Reader.new
invoice = reader.read(xml_string)
invoice = reader.read(nokogiri_document)  # parsed with your own options
```

### `read(xml) → BillingDocument`

Reads a CII D16B invoice, given as an XML string or a parsed `Nokogiri::XML::Document`, and returns the appropriate model class based on the type code (e.g. `CreditNote` for 381, `CorrectedInvoice` for 384). Falls back to `Invoice` for type code 380 and unknown codes.

**Parameters:**
- `xml` (`String`, `IO`, `Pathname` or `Nokogiri::XML::Document`) — Valid CII CrossIndustryInvoice XML, or a document parsed from it. A document is read as it is, without parsing it again or changing it, so you choose the parse options, e.g. `HUGE` for an embedded attachment above 10 MB. Any other input, such as a String, an open file or the `Pathname` of a file, is handed to Nokogiri and parsed strictly with the default limits of libxml2

**Returns:** `Zugpferd::Model::Invoice`, `Zugpferd::Model::CreditNote`, or other `BillingDocument` subtype

**Raises:**
- `Nokogiri::XML::SyntaxError` if `xml` is not a document and is not well-formed XML
- `ArgumentError` if `xml` is a document without a root element, or an HTML document (`Nokogiri::HTML4::Document`, `Nokogiri::HTML5::Document`)
- `Zugpferd::CII::Reader::MissingTaxTotalError`, a `Zugpferd::MissingValueError`, if the invoice total VAT amount (BT-110) is missing and the VAT breakdown (BG-23) is empty or does not sum to 0
- `Zugpferd::InvalidValueError` if a decimal is not an `xsd:decimal` (for example `1e3`, `1_000` or `NaN`) or has more than 30 digits, if a date is not in format 102 (exactly eight digits, `YYYYMMDD`), or if a charge indicator is not an `xsd:boolean`
- `Zugpferd::MissingValueError` if a mandatory amount, quantity or charge indicator is missing (BT-110 may be missing, see `MissingTaxTotalError`)
- `Zugpferd::ConflictingValueError` if the net and the gross price of a line carry different base quantities (BT-149) or different unit codes of it (BT-150)

## Writer

```ruby
writer = Zugpferd::CII::Writer.new
xml_string = writer.write(invoice)
```

The writer raises `Zugpferd::StrictError` for the amounts with more than two decimals and the codes that are not in their code list instead of writing them, see [Amounts and Codes the Writers Refuse](/guide/writing#amounts-and-codes-the-writers-refuse).

### `write(invoice) → String`

Serializes a billing document to a CII CrossIndustryInvoice XML string.

**Parameters:**
- `invoice` (`Zugpferd::Model::BillingDocument`, or a [`Zugpferd::Outgoing::BillingDocument`](/api/outgoing)) — The document to serialize

**Returns:** `String` — UTF-8 encoded XML

**Raises:**
- `Zugpferd::UnwritableValueError` if there is more than one preceding invoice (BG-3), if the payment account name (BT-85) or the payment service provider identifier (BT-86) comes without the payment account identifier (BT-84), if the value added tax point date (BT-7) or its code (BT-8) comes without a VAT breakdown entry (BG-23), or if an item price discount (BT-147) comes without the gross price (BT-148), see [Data the Writers Refuse](/guide/writing#data-the-writers-refuse)
- `Zugpferd::StrictError` if an amount has more than two decimals or a code is not in its code list; it holds every such value, see [Amounts and Codes the Writers Refuse](/guide/writing#amounts-and-codes-the-writers-refuse)

## CII Namespaces

| Prefix | URI |
|--------|-----|
| `rsm` | `urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100` |
| `ram` | `urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100` |
| `udt` | `urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100` |
| `qdt` | `urn:un:unece:uncefact:data:standard:QualifiedDataType:100` |

## CII-Specific Notes

- Dates use format code `102` (YYYYMMDD), e.g. `20240115`
- The creditor reference identifier (BT-90) is at the settlement level as `ram:CreditorReferenceID`
- A seller (BT-29) or buyer identifier (BT-46) without a scheme is `ram:ID`, one with a scheme `ram:GlobalID` with `schemeID`. The schema puts every `ram:ID` before the first `ram:GlobalID`, so the writer writes the seller identifiers without a scheme first
- The mandate reference (BT-89) is inside `ram:SpecifiedTradePaymentTerms/ram:DirectDebitMandateID`
- Tax information on line items is in `ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax`, not in `ram:SpecifiedTradeProduct`
- The charge indicator uses `udt:Indicator` with string values `"true"` / `"false"`
- CII may omit the invoice total VAT amount (BT-110) on invoices without VAT. The reader then sets it to `0` and takes the currency from the document currency (BT-5), so the writers output `0` for it
