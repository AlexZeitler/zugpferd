---
outline: deep
---

# PDF/A-3 Embedding

Embed XML invoices into PDF/A-3 documents to create ZUGFeRD / Factur-X hybrid invoices. The embedded PDF contains both a human-readable invoice and the machine-readable XML data.

## Prerequisites

[Ghostscript](https://ghostscript.com/) must be installed on your system:

```bash
# Debian / Ubuntu
sudo apt-get install ghostscript

# Arch Linux
sudo pacman -S ghostscript

# macOS
brew install ghostscript

# Verify
gs --version
```

Then download the required PDF artifacts:

```bash
bin/setup-schemas
```

This downloads `zugferd.ps` and the sRGB ICC color profile into `vendor/zugferd/`.

## Basic Usage

```ruby
require "zugpferd"
require "zugpferd/pdf"  # explicit opt-in for PDF support

# Build and serialize an invoice (CII is typical for ZUGFeRD)
invoice = Zugpferd::Model::Invoice.new(
  number: "RE-2024-001",
  issue_date: Date.new(2024, 6, 15),
  currency_code: "EUR"
)
# ... configure seller, buyer, line items, totals ...
xml = Zugpferd::CII::Writer.new.write(invoice)

# Embed into an existing PDF
embedder = Zugpferd::PDF::Embedder.new
embedder.embed(
  pdf_path: "rechnung.pdf",
  xml: xml,
  output_path: "rechnung_zugferd.pdf"
)
```

The output is a PDF/A-3 compliant file with the XML attached as `factur-x.xml`.

## In-Memory Embedding

If the PDF exists only in memory, e.g. generated with Prawn and delivered with Rails `send_data`, use `Zugpferd::PDF::InMemoryEmbedder`.
Its `embed` takes the PDF as a String or an IO and returns the resulting PDF/A-3 as a binary String:

```ruby
pdf = Prawn::Document.new { text "Rechnung RE-2024-001" }.render

zugferd_pdf = Zugpferd::PDF::InMemoryEmbedder.new.embed(pdf: pdf, xml: xml)

send_data zugferd_pdf, filename: "rechnung.pdf", type: "application/pdf"
```

`version:`, `conformance_level:`, `xml_modified_at:` and the exceptions work as for `Embedder#embed`; `ArgumentError` is also raised when `pdf` is empty or neither a String nor an IO.
`InMemoryEmbedder` writes no temporary files: it passes the XML and the PDF to Ghostscript on stdin and reads the result from stdout. Ghostscript is still required.

## Versions and Conformance Levels

The `version` parameter controls which ZUGFeRD/Factur-X version metadata is written:

| Version | XML Filename | Profiles |
|---------|-------------|----------|
| `"2p1"` (default) | `factur-x.xml` | MINIMUM, BASIC WL, BASIC, EN 16931, EXTENDED, XRECHNUNG |
| `"2p0"` | `zugferd-invoice.xml` | MINIMUM, BASIC WL, BASIC, EN 16931, EXTENDED, XRECHNUNG |
| `"1p0"` | `ZUGFeRD-invoice.xml` | BASIC, COMFORT, EXTENDED |

::: warning Conformance level must match the CIUS
If your invoice uses the XRechnung CIUS (i.e. `customization_id` contains `urn:xeinkauf.de:kosit:xrechnung_3.0`), you **must** set `conformance_level: "XRECHNUNG"`. A mismatch will cause validation warnings in downstream systems.
:::

```ruby
# XRechnung invoice → conformance_level must be "XRECHNUNG"
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  version: "2p1",
  conformance_level: "XRECHNUNG"
)

# Plain EN 16931 invoice (no national CIUS) → "EN 16931"
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  version: "2p1",
  conformance_level: "EN 16931"
)

# ZUGFeRD 1.0
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  version: "1p0",
  conformance_level: "EXTENDED"
)
```

## Modification Date of the XML

The embedded file carries the date of its last modification (`ModDate`), as the Factur-X specification asks for in chapter 6.2. `embed` writes the time of embedding. To write the date of the invoice data instead, e.g. so that two runs give the same date, pass it:

```ruby
embedder.embed(pdf_path: "rechnung.pdf", xml: xml, output_path: "rechnung_zugferd.pdf",
               xml_modified_at: invoice_created_at)
```

## Error Handling

```ruby
begin
  embedder.embed(pdf_path: "input.pdf", xml: xml, output_path: "output.pdf")
rescue Zugpferd::PDF::Embedder::GhostscriptNotFound
  # Ghostscript is not installed or not in PATH
rescue Zugpferd::PDF::Embedder::EmbedError => e
  # Ghostscript failed — e.message contains stderr output
rescue ArgumentError => e
  # Invalid version, conformance level, or missing input file
end
```

## How It Works

Under the hood, the embedder:

1. Writes the XML to a temporary file
2. Invokes Ghostscript with `-dPDFA=3` and the vendored `zugferd.ps` PostScript program
3. Ghostscript converts the input PDF to PDF/A-3, embeds the XML with correct AF arrays, AFRelationship, XMP metadata, and ICC color profile
4. Cleans up temporary files

The vendored `zugferd.ps` and `default_rgb.icc` files are sourced from the Ghostscript project, ensuring consistent behavior independent of the installed Ghostscript version.

## Validating the Output

For production use, validate generated PDFs with [veraPDF](https://verapdf.org/) (PDF/A-3 structure) or [Mustangproject](https://www.mustangproject.org/) (full ZUGFeRD validation). Both are available as Docker containers — see [Docker Setup](#docker-setup).

### Docker Setup

```yaml
# docker-compose.yml
services:
  verapdf:
    image: verapdf/rest:latest
    ports:
      - "8080:8080"

  mustang:
    build: docker/mustang
```

```bash
# Start veraPDF
docker compose up -d verapdf

# Build Mustangproject image
docker compose build mustang
```

### veraPDF (PDF/A-3 compliance)

```ruby
require "zugpferd/validation/pdf_validator"

validator = Zugpferd::Validation::PdfValidator.new
result = validator.validate("output.pdf", profile: "3b")

if result.compliant
  puts "PDF/A-3b compliant"
else
  result.failures.each { |f| puts f[:description] }
end
```

### Mustangproject (full ZUGFeRD validation)

```ruby
require "zugpferd/validation/mustang_validator"

validator = Zugpferd::Validation::MustangValidator.new
result = validator.validate("output.pdf")

if result.valid
  puts "ZUGFeRD valid"
else
  puts result.output
end
```

`result.valid` is true only when Mustangproject's report says valid for the PDF and the XML. Its exit code follows the XML alone, so an invalid PDF/A still exits 0.
