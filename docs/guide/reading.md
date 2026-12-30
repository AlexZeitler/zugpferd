---
outline: deep
---

# Reading Documents

Zugpferd can read XRechnung and ZUGFeRD documents in both UBL 2.1 and UN/CEFACT CII into the same data model.

```ruby
reading = Zugpferd::Reader.read(File.read("invoice.xml"))  # finds out whether it is UBL or CII
reading.document  # => #<Zugpferd::Model::Invoice ...>
reading.syntax    # => Zugpferd::SyntaxBinding::CII_D16B
reading.unread    # => [], or what the invoice holds and the document does not
```

## What the Readers Check

You cannot control what someone else sends you, and an invoice that breaks a rule has to be readable to be checked or rejected. So the readers check no business rule: a missing value is `nil`, and an amount of `10.005` or the unit code `Stk` stays as it is.

They refuse what is no UBL or CII invoice in the first place:

| Raises | For |
|--------|-----|
| `Nokogiri::XML::SyntaxError` | XML that is not well-formed |
| `Zugpferd::DoctypeError` | XML with a document type declaration (`DOCTYPE`). Its entities are not resolved, so their values would be read as empty |
| `Zugpferd::UnknownSyntaxError` | A root element of neither syntax (`Zugpferd::Reader` and the converters) |
| `Zugpferd::InvalidValueError` | A value that is not of its XML data type, e.g. `1.234,56` as an amount |

To check an invoice you received, ask for it. `Zugpferd::Rules` knows the mandatory values, decimals, code lists, VAT categories and periods of EN 16931; it does not replace the [validator](/guide/validation):

```ruby
findings = Zugpferd::Rules.check(reading.to_document, reading.syntax)
findings.map(&:message)  # => ['BT-130: a code of its code list (BR-CL-23), got "Stk"']
```

## What Was Not Read

The readers read the business terms of EN 16931. An invoice can hold more, e.g. the sub invoice lines (`cac:SubInvoiceLine`) or third party payments (`cac:PrepaidPayment`) of the XRechnung extension. `unread` lists each element with a text that no business term took:

```ruby
reading.unread.map { |element| [element.path, element.value] }
# => [["/ubl:Invoice/cac:InvoiceLine[1]/cac:SubInvoiceLine[1]/cbc:ID", "1 1"], ...]
```

It also has a second value where EN 16931 has a place for one, e.g. another base quantity (BT-149) at the gross price than at the net price in CII. It looks at elements, not at attributes.

## UBL Documents

The UBL reader returns a `CreditNote` for a `<CreditNote>` root element. For an `<Invoice>` it takes the model class from the type code, as the CII reader does:

```ruby
xml = File.read("invoice_ubl.xml")
doc = Zugpferd::UBL::Reader.new.read(xml)
doc.class      # => Zugpferd::Model::Invoice, Zugpferd::Model::CreditNote, Zugpferd::Model::CorrectedInvoice, etc.
doc.type_code  # => "380" for Invoice, "381" for CreditNote
```

## CII Documents

The CII reader maps the type code to the appropriate model class (e.g. `CreditNote` for 381 and the other credit note codes of EN 16931, `CorrectedInvoice` for 384). Unknown codes give an `Invoice`; `type_code` keeps the code from the file:

```ruby
xml = File.read("invoice_cii.xml")
doc = Zugpferd::CII::Reader.new.read(xml)
doc.class  # => Zugpferd::Model::Invoice, Zugpferd::Model::CreditNote, etc.
```

## Reading a Document You Parsed Yourself

`read` also accepts a `Nokogiri::XML::Document`. The reader uses it as it is: it neither parses it again nor changes it, so you can parse once with your own options and validate the same document against the XSD before or after reading.

This is what you need for invoices with large embedded attachments (BT-125, `cbc:EmbeddedDocumentBinaryObject` in UBL, `ram:AttachmentBinaryObject` in CII). A String is parsed with the default limits of libxml2, which reject a text node above 10 MB with `Nokogiri::XML::SyntaxError: ... Text node too long, try XML_PARSE_HUGE`. Zugpferd never switches on `HUGE` by itself: lifting these limits for untrusted input is your decision, for example after checking the file size.

```ruby
options = Nokogiri::XML::ParseOptions.new.strict.nonet
options.huge if size_checked   # your own decision
document = Nokogiri::XML(File.read("invoice.xml"), nil, nil, options)

invoice = Zugpferd::UBL::Reader.new.read(document)  # or Zugpferd::CII::Reader
```

A document without a root element raises an `ArgumentError`, and so does an HTML document (`Nokogiri::HTML`): the HTML parser drops the namespaces, so the reader would find nothing. Any other input is handed to Nokogiri as before, so an open `File`, a `StringIO` or the `Pathname` of a file is read like a String.

## Accessing Document Data

After reading, all document types share the same attributes:

```ruby
# Header
doc.number            # BT-1: Document number
doc.issue_date        # BT-2: Issue date (Date object)
doc.due_date          # BT-9: Due date (Date object)
doc.type_code         # BT-3: Document type code (e.g. "380")
doc.currency_code     # BT-5: Currency code (e.g. "EUR")
doc.buyer_reference   # BT-10: Buyer reference
doc.notes.each do |note|
  note.content        # BT-22: Invoice note
  note.subject_code   # BT-21: its subject code, e.g. "AAI"
end
doc.payment_terms     # BT-20: Payment terms

# Parties
doc.seller.name                    # BT-27: Seller name
doc.seller.vat_identifier          # BT-31: Seller VAT identifier
doc.seller.postal_address.city_name  # BT-37: Seller city
doc.seller.identifiers.each do |identifier|
  identifier.value                 # BT-29: Seller identifier
  identifier.scheme                # BT-29-1: its scheme, e.g. "0088"
end
doc.seller.electronic_address.value  # BT-34: Seller electronic address
doc.buyer.name                     # BT-44: Buyer name
doc.buyer.identifier&.value        # BT-46: Buyer identifier

# Line items
doc.line_items.each do |line|
  line.id                    # BT-126: Line identifier
  line.invoiced_quantity     # BT-129: Quantity
  line.unit_code             # BT-130: Unit code
  line.line_extension_amount # BT-131: Line total
  line.item.name             # BT-153: Item name
  line.price.amount          # BT-146: Item net price
  line.allowance_charges.each do |ac|
    ac.charge?               # true: charge (BG-28), false: allowance (BG-27)
    ac.amount                # BT-136/BT-141: Amount, already part of the line total
    ac.reason                # BT-139/BT-144: Reason
  end
end

# Totals
totals = doc.monetary_totals
totals.line_extension_amount   # BT-106: Sum of line totals
totals.tax_exclusive_amount    # BT-109: Total without VAT
totals.tax_inclusive_amount    # BT-112: Total with VAT
totals.payable_amount          # BT-115: Amount due

# Tax breakdown
doc.tax_breakdown.subtotals.each do |sub|
  sub.taxable_amount   # BT-116: Tax base amount
  sub.tax_amount       # BT-117: Tax amount
  sub.category_code    # BT-118: Tax category (e.g. "S")
  sub.percent          # BT-119: Tax rate
end
```

## Monetary Values

All monetary values are `BigDecimal`:

```ruby
doc.monetary_totals.payable_amount.class  # => BigDecimal
```

The readers accept only the notation of `xsd:decimal`: digits with an optional sign and decimal point, surrounded by optional whitespace. Values such as `1e3`, `1_000`, `NaN` or `Infinity`, and values with more than 30 digits, raise a `Zugpferd::InvalidValueError`. It names the business term and inherits from `Zugpferd::Error`:

```ruby
begin
  doc = Zugpferd::UBL::Reader.new.read(xml)
rescue Zugpferd::InvalidValueError => e
  e.business_term  # => "BT-115"
  e.value          # => "1e3"
end
```

An amount or quantity that is missing is `nil`. An element that is there but empty, such as `<cbc:PayableAmount/>`, holds a value that is not a decimal and raises `InvalidValueError` with the value `""`.

CII leaves out the invoice total VAT amount (BT-110) of an invoice without VAT, where UBL states 0. It is read as 0 if the VAT breakdown sums to 0, else as `nil`.

## Dates

All dates are `Date` objects. The UBL reader accepts only `xsd:date` (`2024-01-15`, optionally with a time zone such as `2024-01-15+01:00`, which it drops). The CII reader accepts only format 102, exactly eight digits (`20240115`). Any other notation, and days that do not exist such as `2024-02-30`, raise a `Zugpferd::InvalidValueError` with the business term, for example `BT-2`.

## Hash and JSON

Every document and every part of it has `to_h`, `as_json` and `to_json`. Both readers give the same model, so a document gives the same keys whether it was read from UBL or from CII.

```ruby
doc = Zugpferd::CII::Reader.new.read(xml)

doc.to_h[:monetary_totals][:payable_amount]  # => 0.119e3 (BigDecimal)
doc.to_json
# => {"additional_documents":[],"allowance_charges":[],"buyer":{...},...,
#     "issue_date":"2024-01-15",...,"monetary_totals":{...,"payable_amount":"119",...},...}
JSON.pretty_generate(doc)
```

The keys are the attribute names of the [data model](/api/models), sorted. Every attribute is there, an unset one as `nil` (`null` in JSON), so every document has the same keys.

The JSON follows the data model and is no stable exchange format: a breaking change of the model, such as a renamed or replaced attribute, changes the JSON as well. Keep that in mind before you store it or hand it to another system.

`to_h` keeps the values of the model: amounts are `BigDecimal`, dates are `Date`, an attached document (BT-125) is its bytes. `as_json` and `to_json` write what JSON has a type for. JSON has no decimal, date or binary type, so:

| Model | JSON | Example |
|-------|------|---------|
| `BigDecimal` (amounts, prices, quantities, percentages) | String of its digits, as the writers write it | `"119"`, `"100.5"` |
| `Date` | String in ISO 8601 | `"2024-01-15"` |
| `AdditionalDocument#content` (BT-125) | String in Base64, as in the XML | `"JVBERi0xLjcK..."` |
| `String`, `true`, `false`, `nil` | as they are | `"01067"`, `false`, `null` |

Amounts are strings on purpose: most JSON parsers, among them JavaScript's and Ruby's default, read a JSON number as a binary floating point number, so `12345678901234567.89` would come back as `12345678901234568`. RFC 7493 (I-JSON) recommends a string for numbers that must stay exact. To read them back as decimals:

```ruby
data = JSON.parse(json)
BigDecimal(data["monetary_totals"]["payable_amount"])  # => 0.119e3
```

Rails calls `as_json` for `render json: doc`.
