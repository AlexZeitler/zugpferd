---
outline: deep
---

# Reading Documents

Zugpferd can read XRechnung and ZUGFeRD documents in both UBL 2.1 and UN/CEFACT CII into the same data model.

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
doc.note              # BT-22: Document note

# Parties
doc.seller.name                    # BT-27: Seller name
doc.seller.vat_identifier          # BT-31: Seller VAT identifier
doc.seller.postal_address.city_name  # BT-37: Seller city
doc.buyer.name                     # BT-44: Buyer name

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

A mandatory amount or quantity that is missing, such as the amount due for payment (BT-115) or the invoiced quantity of a line (BT-129), raises a `Zugpferd::MissingValueError`. It names the business term as well, so one `rescue` covers both:

```ruby
begin
  doc = Zugpferd::CII::Reader.new.read(xml)
rescue Zugpferd::InvalidValueError, Zugpferd::MissingValueError => e
  e.business_term  # => "BT-115"
  e.message        # => "BT-115 is missing"
end
```

Missing means that the element is not there. An element that is there but empty, such as `<cbc:PayableAmount/>`, holds a value that is not a decimal and raises `InvalidValueError` with the value `""`.

CII has a place for the item price base quantity (BT-149) and its unit code (BT-150) at the net and at the gross price of a line, EN 16931 has one value for both. If both prices carry one and the two differ, the CII reader raises a `Zugpferd::ConflictingValueError` instead of picking one. Quantities are compared as decimals, so `1` and `1.0000` are equal:

```ruby
begin
  doc = Zugpferd::CII::Reader.new.read(xml)
rescue Zugpferd::ConflictingValueError => e
  e.business_term  # => "BT-149"
  e.values         # => { "the net price" => "500", "the gross price" => "1" }
  e.message        # => 'BT-149 conflicts: "500" at the net price, "1" at the gross price'
end
```

All three inherit from `Zugpferd::Error`. The `MissingTaxTotalError` of the CII reader is a `MissingValueError` with the business term `BT-110`, so every error the readers raise for a value names its business term.

## Dates

All dates are `Date` objects. The UBL reader accepts only `xsd:date` (`2024-01-15`, optionally with a time zone such as `2024-01-15+01:00`, which it drops). The CII reader accepts only format 102, exactly eight digits (`20240115`). Any other notation, and days that do not exist such as `2024-02-30`, raise a `Zugpferd::InvalidValueError` with the business term, for example `BT-2`.
