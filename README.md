<p align="center">
  <img src="docs/public/logo-readme.svg" alt="Zugpferd logo" width="186">
</p>

<h1 align="center">Zugpferd</h1>

<p align="center">ZUGFeRD, XRechnung and EN 16931 e-invoicing for Ruby.</p>

<p align="center">
  <a href="https://rubygems.org/gems/zugpferd"><img src="https://img.shields.io/badge/Ruby_Gem-C9283E" alt="Ruby Gem"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/MIT_License-2E7D46" alt="MIT License"></a>
</p>

A Ruby library for reading and writing **XRechnung** and **ZUGFeRD** electronic invoices (e-Rechnung) according to **EN 16931**, supporting both **UBL 2.1** and **UN/CEFACT CII** syntaxes.

Built for Ruby developers integrating XRechnung or ZUGFeRD e-invoicing into their applications.

## Features

- Syntax-agnostic data model based on EN 16931 Business Terms (BTs)
- UBL 2.1 Reader & Writer (Invoice and Credit Note)
- UN/CEFACT CII Reader & Writer
- PDF/A-3 embedding via Ghostscript — create ZUGFeRD / Factur-X hybrid invoices
- PDF extraction — read the invoice XML from a received ZUGFeRD / Factur-X / XRechnung PDF (needs the `pdf-reader` gem)
- XSD and Schematron validation (EN 16931 + XRechnung) — optional, requires Java + Saxon
- Supported document types:
  - `380` — Commercial Invoice
  - `381` — Credit Note (UBL: separate `<CreditNote>` root element), also the other credit note codes of EN 16931: `81`, `83`, `261`, `262`, `296`, `308`, `396`, `420`, `458`, `532`
  - `384` — Corrected Invoice
  - `389` — Self-billed Invoice
  - `326` — Partial Invoice
  - `386` — Prepayment Invoice
- No Rails dependency
- BigDecimal for all monetary amounts
- Hash and JSON of every document (`to_h`, `to_json`), the same for UBL and CII

## Installation

```ruby
# Gemfile
gem "zugpferd"
```

```bash
bundle install
```

Or install directly:

```bash
gem install zugpferd
```

## Usage

### Reading a UBL invoice

```ruby
require "zugpferd"

xml = File.read("invoice_ubl.xml")
invoice = Zugpferd::UBL::Reader.new.read(xml)

puts invoice.number          # BT-1
puts invoice.seller.name     # BG-4
puts invoice.type_code       # "380", "381", etc.

invoice.line_items.each do |line|
  puts "#{line.item.name}: #{line.line_extension_amount}"
end
```

### Reading a CII invoice

```ruby
xml = File.read("invoice_cii.xml")
invoice = Zugpferd::CII::Reader.new.read(xml)
```

The data model is identical regardless of whether UBL or CII is used.

### Reading a document you parsed yourself

`read` also accepts a `Nokogiri::XML::Document`. The reader uses it as it is: it neither parses it again nor changes it, so you can parse once with your own options and validate the same document against the XSD before or after reading.

This is what you need for invoices with large embedded attachments (BT-125, `cbc:EmbeddedDocumentBinaryObject` in UBL, `ram:AttachmentBinaryObject` in CII). A String is parsed with the default limits of libxml2, which reject a text node above 10 MB with `Nokogiri::XML::SyntaxError: ... Text node too long, try XML_PARSE_HUGE`. Zugpferd never switches on `HUGE` by itself: lifting these limits for untrusted input is your decision, for example after checking the file size.

```ruby
options = Nokogiri::XML::ParseOptions.new.strict.nonet
options.huge if size_checked   # your own decision
document = Nokogiri::XML(File.read("invoice.xml"), nil, nil, options)

invoice = Zugpferd::UBL::Reader.new.read(document)  # or Zugpferd::CII::Reader
```

A document without a root element raises an `ArgumentError`, and so does an HTML document (`Nokogiri::HTML`): the HTML parser drops the namespaces, so the reader would find nothing. Any other input is handed to Nokogiri as before, so an open `File`, a `StringIO` or the `Pathname` of a file is read like a String.

### Writing a UBL invoice

```ruby
invoice = Zugpferd::Model::Invoice.new(
  number: "INV-2024-001",
  issue_date: Date.today,
  type_code: "380",
  currency_code: "EUR",
)

invoice.seller = Zugpferd::Model::Seller.new(name: "Seller GmbH")
invoice.buyer  = Zugpferd::Model::Buyer.new(name: "Buyer AG")

# ... set line items, tax, totals, payment ...

xml = Zugpferd::UBL::Writer.new.write(invoice)
File.write("output.xml", xml)
```

### Writing a Credit Note

```ruby
credit_note = Zugpferd::Model::CreditNote.new(
  number: "CN-2024-001",
  issue_date: Date.today,
)

# The writer automatically generates <CreditNote> instead of <Invoice>
xml = Zugpferd::UBL::Writer.new.write(credit_note)
```

### Converting between syntaxes

```ruby
result = Zugpferd::UBL::Converter.new.convert(cii_xml)  # or CII::Converter
result.xml       # the invoice as UBL
result.findings  # rules it breaks, of those Zugpferd::Rules knows
result.unread    # what the source holds and the result does not
```

The converter changes no value and refuses none because of a rule. Look at `unread` before you use the result, and keep the original: the converted invoice is a copy.

### Converting to JSON

```ruby
invoice = Zugpferd::CII::Reader.new.read(cii_xml)
invoice.to_h     # every attribute, values as in the model (BigDecimal, Date)
invoice.to_json  # amounts as decimal strings ("119.5"), dates in ISO 8601, attachments in Base64
```

### Creating a ZUGFeRD / Factur-X PDF

Requires [Ghostscript](https://ghostscript.com/) installed on the system, and its `zugferd.ps`: Homebrew's Ghostscript includes it; on Debian and Ubuntu set its path with `Zugpferd.configure { |config| config.zugferd_ps_path = ... }`. See [zugferd.ps](https://zugpferd.dev/guide/pdf-embedding#zugferd-ps).

```ruby
require "zugpferd"
require "zugpferd/pdf"  # explicit opt-in

xml = Zugpferd::CII::Writer.new.write(invoice)

embedder = Zugpferd::PDF::Embedder.new
embedder.embed(
  pdf_path: "rechnung.pdf",
  xml: xml,
  output_path: "rechnung_zugferd.pdf",
  profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG  # ZUGFERD_2_1_EN16931 for non-XRechnung invoices
)
```

### Reading the invoice from a ZUGFeRD / Factur-X PDF

Requires the [pdf-reader](https://github.com/yob/pdf-reader) gem in your Gemfile (`gem "pdf-reader", "~> 2.16"`). zugpferd does not install it.

```ruby
require "zugpferd"
require "zugpferd/pdf"  # explicit opt-in

result = Zugpferd::PDF::Extractor.new.extract(pdf_path: "rechnung.pdf")
result.filename  # => "factur-x.xml"
invoice = result.read  # CII::Reader or UBL::Reader
```

### Validating an invoice

Requires Java and Saxon HE. Install via `bin/setup-schemas`.

```ruby
require "zugpferd"
require "zugpferd/validation"  # explicit opt-in, requires Java + Saxon

xml = Zugpferd::CII::Writer.new.write(invoice)

validator = Zugpferd::Validation::SchematronValidator.new(schemas_path: "vendor/schemas")
errors = validator.validate(xml, rule_set: :xrechnung_cii)
fatals = errors.select { |e| e.flag == "fatal" }

if fatals.any?
  fatals.each { |e| puts "[#{e.id}] #{e.text}" }
end
```

## Data Model

The model maps to the Business Groups of EN 16931:

| Class | Business Group | Description |
|-------|---------------|-------------|
| `Model::Invoice` | BG-0 | Commercial Invoice (380) |
| `Model::CreditNote` | BG-0 | Credit Note (381) |
| `Model::CorrectedInvoice` | BG-0 | Corrected Invoice (384) |
| `Model::SelfBilledInvoice` | BG-0 | Self-billed Invoice (389) |
| `Model::PartialInvoice` | BG-0 | Partial Invoice (326) |
| `Model::PrepaymentInvoice` | BG-0 | Prepayment Invoice (386) |
| `Model::Seller` | BG-4 | Seller |
| `Model::Buyer` | BG-7 | Buyer |
| `Model::Identifier` | | Identifier with its scheme, e.g. of the seller (BT-29) |
| `Model::SellerAddress` | BG-5 | Seller postal address |
| `Model::BuyerAddress` | BG-8 | Buyer postal address |
| `Model::DeliverToAddress` | BG-15 | Deliver to address |
| `Model::SellerContact` | BG-6 | Seller contact |
| `Model::BuyerContact` | BG-9 | Buyer contact |
| `Model::LineItem` | BG-25 | Invoice line |
| `Model::Item` | BG-31 | Item information |
| `Model::Price` | BG-29 | Price details |
| `Model::MonetaryTotals` | BG-22 | Document totals |
| `Model::TaxBreakdown` | BG-23 | VAT breakdown |
| `Model::PaymentInstructions` | BG-16 | Payment information |
| `Model::AllowanceCharge` | BG-20 / BG-21 | Allowances and charges |
| `Model::LineAllowanceCharge` | BG-27 / BG-28 | Allowances and charges of an invoice line |
| `Model::PrecedingInvoice` | BG-3 | Preceding invoice reference |

## Requirements

- Ruby >= 3.2
- nokogiri ~> 1.16
- bigdecimal >= 3.1

## Development

```bash
bundle install
bin/setup-schemas    # Downloads XSD schemas, CEN Schematron, XRechnung test suite
bundle exec rake test
bundle exec rake standard:fix   # Applies Standard Ruby, the style CI checks
```

## License

MIT
