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

## Without Ghostscript (experimental)

`Zugpferd::PDF::IncrementalEmbedder` embeds the XML without Ghostscript. It is experimental: its API may change.

`Embedder` with Ghostscript is and will stay the more accurate way: it converts the PDF to PDF/A-3, so it produces a valid result from input `IncrementalEmbedder` has to reject or take on trust. `IncrementalEmbedder` is not meant to catch up with it and never will be. It is for setups that cannot run Ghostscript and whose PDFs already meet PDF/A.

It takes the PDF as a String or an IO and returns the PDF/A-3 as a String, so nothing touches the file system. It needs the `pdf-reader` gem:

```ruby
# Gemfile
gem "pdf-reader", "~> 2.16"
```

It appends the XML, its file specification and the updated XMP metadata as an incremental update. The input's bytes stay as they are; nothing is converted or repaired. So someone has to vouch that the PDF meets PDF/A: the producer, or you.

### A PDF/A export: the producer vouches

A PDF that declares PDF/A-2 or PDF/A-3 in its XMP metadata, e.g. exported as PDF/A by LibreOffice, is taken as it is. The embedder raises the declaration to part 3 and keeps the conformance level (B, U or A):

```ruby
zugferd_pdf = Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: File.binread("rechnung-pdfa.pdf"), xml: xml)
```

### A PDF from Chrome or Prawn: you vouch

Chrome (and so Ferrum, ferrum_pdf and Grover) and Prawn declare no PDF/A. With `declare_pdfa: true` you vouch that the PDF meets PDF/A-3b, and the embedder adds what such a PDF lacks: XMP metadata that declares PDF/A-3b and repeats the Info dictionary, an sRGB output intent and a file identifier.

```ruby
pdf = FerrumPdf.render_pdf(html: html)
zugferd_pdf = Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: pdf, xml: xml, declare_pdfa: true)
```

The checks below then run on it as well. For a PDF from Prawn, the common problems are the built-in Helvetica, which is not embedded (register a TrueType font), inline links (`<link href>` with `inline_format`), which write no Print flag (`link_annotation(rect, F: 4, A: {...})` does), and `local:` links, which are Launch actions.

### What it checks, and what it does not

It checks only what it can decide exactly from the PDF's structure: each check answers yes or no and never guesses. Each problem in `NotPdfA#problems` ends with the clause of ISO 19005-3 (PDF/A-3) it breaks. `IncrementalEmbedder::CHECKS` holds this list; this table follows it:

| Checked | How far | ISO 19005-3 | When |
|---|---|---|---|
| the file header is %PDF-1.n | the first bytes of the file | 6.1.2 | always |
| the PDF is not encrypted | the newest trailer | 6.1.3 | always |
| every embedded file has a file specification with /F, /UF and /AFRelationship, a MIME type (/Subtype), and is listed in an /AF array | every file specification in the file, written inline or as an object of its own | 6.8 | always |
| every font has an embedded font program | every font in the file, used or not, so it may reject a valid PDF; PDF/A asks only for the fonts used. Type 3 fonts need no program. It does not check that the program has every glyph the text uses | 6.2.11.4.1 | `declare_pdfa: true` |
| every annotation but a Popup has /F with the Print flag set and Invisible, Hidden, NoView and ToggleNoView not set | the annotations in each page's /Annots | 6.3.2 | `declare_pdfa: true` |
| no action of a type PDF/A forbids, such as Launch or JavaScript | every dictionary in the file whose /S names such a type and whose /Type, if any, is /Action; used or not | 6.5.1 | `declare_pdfa: true` |
| no image XObject has /Interpolate true | image XObjects; inline images inside content streams are not read | 6.2.8 | `declare_pdfa: true` |
| the PDF has no output intent, or a PDF/A one (/S /GTS_PDFA1) | the catalog's /OutputIntents. Without one, the embedder adds the sRGB intent. Next to another kind, e.g. a PDF/X intent, it adds none, since PDF/A requires all output intents to share one profile | 6.2.3 | `declare_pdfa: true` |
| /CreationDate and /ModDate in the Info dictionary are PDF dates | the Info dictionary. The XMP metadata written repeats its dates and cannot repeat one that is no date. veraPDF does not test this for PDF/A-3 | – | `declare_pdfa: true` |

It also refuses a PDF that already has an attachment with the invoice's file name.

For a PDF you vouch for with `declare_pdfa: true`, nothing checks the following; `IncrementalEmbedder::NOT_CHECKED` lists them. You answer for them:

- every character shown has a glyph in its font
- the colours suit the sRGB output intent (ISO 19005-3, 6.2.4.3)
- every annotation but a Popup or Link has an appearance stream (ISO 19005-3, 6.3.3)
- transparency and blend modes
- inline images
- the font dictionaries agree with their font programs, e.g. glyph widths
- every other rule of ISO 19005-3

CSS colours in Chrome and RGB colours in Prawn suit the sRGB output intent; CMYK colours and CMYK JPEGs in Prawn do not. Prawn's `text_annotation` writes no appearance stream. Characters missing from a font, e.g. in a customer's name, are drawn with the font's `.notdef` glyph, which PDF/A does not allow; Prawn's `fallback_fonts` helps.

A check that fails raises `NotPdfA`, as does a PDF/A-1 or a PDF nobody vouches for. An encrypted PDF or one that is no PDF 1.x raises `Unsupported`:

```ruby
begin
  Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: pdf, xml: xml, declare_pdfa: true)
rescue Zugpferd::PDF::IncrementalEmbedder::NotPdfA => e
  e.problems # e.g. ["object 12: font Helvetica is not embedded (in Prawn: ...) (ISO 19005-3, 6.2.11.4.1)"]
end
```

For a PDF that needs a conversion, use `Embedder` with Ghostscript.

### Verifying the output

A PDF vouched for that does not meet PDF/A gives an output that does not either. Validate the output with veraPDF, which checks the PDF/A, and Mustangproject, which checks the invoice and its metadata; see [Validating the Output](#validating-the-output) below. Do so in your own CI, with the same producer and version you use in production: a new Chrome version can change its output, and the checks above do not replace a validation.

The test suite checks the output with veraPDF and Mustangproject for LibreOffice's PDF/A-3 export, a PDF/A-3 that qpdf rewrote with object streams, Ghostscript's PDF/A-2 export, and, with `declare_pdfa: true`, Chromium and Prawn. It also embeds the same input with both embedders and compares the attachment, its file specification and the ZUGFeRD / Factur-X metadata.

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
