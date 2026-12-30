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

### zugferd.ps

`Embedder` and `InMemoryEmbedder` also need `zugferd.ps`, the PostScript program from the Ghostscript project that builds the ZUGFeRD PDF. It belongs to Ghostscript and comes under Ghostscript's licence (AGPL), so it is not part of the zugpferd gem. The embedders take:

1. **A path you give**, with `zugferd_ps_path:` or `Zugpferd.configure`. It is used as it is, and nothing is looked up.
2. Without one, **Ghostscript's own copy**, on its search path (including `GS_LIB`), looked up once per process. Homebrew's Ghostscript includes it; Debian's and Ubuntu's packages leave it out.

If neither gives a `zugferd.ps`, `embed` raises `Zugpferd::PDF::EmbedError` and names the ways out.

Where the file comes from is your choice. To pin and vet it yourself, take the `zugferd.ps` of your Ghostscript from Artifex's `ghostpdl` repository (`lib/zugferd.ps`; zugpferd is tested with Ghostscript 10.08.1's). Put it in place when you build your image or server, since production file systems are often read-only, and set its path once for the whole application, e.g. in a Rails initializer:

```ruby
# config/initializers/zugpferd.rb
Zugpferd.configure do |config|
  config.zugferd_ps_path = "/opt/zugferd/zugferd.ps"
end
```

or for one embedder, which wins over the configuration:

```ruby
embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: "/opt/zugferd/zugferd.ps")
```

The path can also point into a gem that ships `zugferd.ps`, such as `zugpferd-zugferd-ps` (from 10.08.1.1). zugpferd does not depend on it or look for it; your app decides:

```ruby
# Gemfile: gem "zugpferd-zugferd-ps"
require "zugpferd/zugferd_ps"

Zugpferd.configure do |config|
  config.zugferd_ps_path = Zugpferd::ZugferdPs.path
end
```

`IncrementalEmbedder` needs neither Ghostscript nor `zugferd.ps`, for PDFs that already meet PDF/A. See [Without Ghostscript](#without-ghostscript-experimental).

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

`profile:`, `xml_modified_at:` and the exceptions work as for `Embedder#embed`; `ArgumentError` is also raised when `pdf` is empty or neither a String nor an IO.
`InMemoryEmbedder` writes no temporary files: it passes the XML and the PDF to Ghostscript on stdin and reads the result from stdout. Ghostscript is still required.

## Choosing an Embedder

| | `Embedder` | `InMemoryEmbedder` | `IncrementalEmbedder` (experimental) |
|---|---|---|---|
| Needs Ghostscript | yes | yes | no, but the `pdf-reader` gem |
| Input and output | file paths | String or IO in, String out | String or IO in, String out |
| Temporary files | the XML | none | none |
| Converts the PDF to PDF/A-3 | yes | yes | no: the PDF must already meet PDF/A-2 or PDF/A-3, declared by its producer or vouched for by you |

Where you can run Ghostscript, use `Embedder` or `InMemoryEmbedder`: they convert the PDF to PDF/A-3 instead of relying on it. `IncrementalEmbedder` is for setups that cannot; see [Without Ghostscript](#without-ghostscript-experimental).

## Profiles

The `profile:` parameter says which ZUGFeRD/Factur-X version and conformance level the PDF states. It is one of the constants of `Zugpferd::PDF::Profile`, a closed set, so a profile that does not exist cannot be passed:

| Version | XML Filename | Constants |
|---------|-------------|----------|
| ZUGFeRD 2.1 / Factur-X 1.0 (default: `ZUGFERD_2_1_EN16931`) | `factur-x.xml` | `ZUGFERD_2_1_MINIMUM`, `_BASIC_WL`, `_BASIC`, `_EN16931`, `_EXTENDED`, `_XRECHNUNG` |
| ZUGFeRD 2.0 | `zugferd-invoice.xml` | `ZUGFERD_2_0_MINIMUM`, `_BASIC_WL`, `_BASIC`, `_EN16931`, `_EXTENDED`, `_XRECHNUNG` |
| ZUGFeRD 1.0 | `ZUGFeRD-invoice.xml` | `ZUGFERD_1_0_BASIC`, `_COMFORT`, `_EXTENDED` |

::: warning Conformance level must match the CIUS
If your invoice uses the XRechnung CIUS (i.e. `customization_id` contains `urn:xeinkauf.de:kosit:xrechnung_3.0`), you **must** use `profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG`. A mismatch will cause validation warnings in downstream systems.
:::

```ruby
# XRechnung invoice → the XRECHNUNG profile
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG
)

# Plain EN 16931 invoice (no national CIUS) → the EN 16931 profile, the default
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931
)

# ZUGFeRD 1.0
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml,
  output_path: "output.pdf",
  profile: Zugpferd::PDF::Profile::ZUGFERD_1_0_EXTENDED
)
```

## Modification Date of the XML

The embedded file carries the date of its last modification (`ModDate`), as the Factur-X specification asks for in chapter 6.2. `embed` writes the time of embedding. To write the date of the invoice data instead, e.g. so that two runs give the same date, pass it:

```ruby
embedder.embed(pdf_path: "rechnung.pdf", xml: xml, output_path: "rechnung_zugferd.pdf",
               xml_modified_at: invoice_created_at)
```

`IncrementalEmbedder#embed` takes `xml_modified_at:` as well.

## Error Handling

```ruby
begin
  embedder.embed(pdf_path: "input.pdf", xml: xml, output_path: "output.pdf")
rescue Zugpferd::PDF::Embedder::GhostscriptNotFound
  # Ghostscript is not installed or not in PATH
rescue Zugpferd::PDF::EmbedError => e
  # Ghostscript failed — e.message contains stderr output
rescue ArgumentError => e
  # Invalid version, conformance level, or missing input file
end
```

`Zugpferd::PDF::EmbedError` is the parent of every error the embedders raise when embedding fails, `GhostscriptNotFound` included, so the same `rescue` works for `InMemoryEmbedder` and `IncrementalEmbedder`. A wrong argument raises `ArgumentError`.

## How It Works

Under the hood, the embedder:

1. Writes the XML to a temporary file
2. Invokes Ghostscript with `-dPDFA=3` and the `zugferd.ps` PostScript program
3. Ghostscript converts the input PDF to PDF/A-3, embeds the XML with correct AF arrays, AFRelationship, XMP metadata, and ICC color profile
4. Cleans up temporary files

zugpferd is tested with the `zugferd.ps` of Ghostscript 10.08.1. It runs small PostScript files of its own before and after it, to correct the XMP version and the AFRelationship it writes, and to set the catalog's /AF where Ghostscript before 10.04.0 does not.

The ICC color profile is the International Color Consortium's `sRGB2014.icc`, shipped with the gem. Its license allows embedding it without restriction, so the output PDF carries no Ghostscript (AGPL) file. All embedders, including `IncrementalEmbedder`, write this profile into the output intent.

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

It checks only what it can decide exactly from the PDF's structure and from what its pages paint: each check answers yes or no and never guesses. Each problem in `NotPdfA#problems` ends with the clause of ISO 19005-3 (PDF/A-3) it breaks. `IncrementalEmbedder::CHECKS` holds this list; this table follows it:

| Checked | How far | ISO 19005-3 | When |
|---|---|---|---|
| the file header is %PDF-1.n | the first bytes of the file | 6.1.2 | always |
| the PDF is not encrypted | the newest trailer | 6.1.3 | always |
| every embedded file has a file specification with /F, /UF and /AFRelationship, a MIME type (/Subtype), and is listed in an /AF array | every file specification in the file, written inline or as an object of its own | 6.8 | always |
| every font has an embedded font program | every font in the file, used or not, so it may reject a valid PDF; PDF/A asks only for the fonts used. Type 3 fonts need no program. It does not check that the program has every glyph the text uses | 6.2.11.4.1 | `declare_pdfa: true` |
| every annotation but a Popup has /F with the Print flag set and Invisible, Hidden, NoView and ToggleNoView not set | the annotations in each page's /Annots | 6.3.2 | `declare_pdfa: true` |
| every annotation but a Popup or Link has an appearance stream (/AP) | the annotations in each page's /Annots; one whose /Rect has neither width nor height needs none | 6.3.3 | `declare_pdfa: true` |
| no action of a type PDF/A forbids, such as Launch or JavaScript | every dictionary in the file whose /S names such a type and whose /Type, if any, is /Action; used or not | 6.5.1 | `declare_pdfa: true` |
| no image XObject has /Interpolate true | image XObjects; inline images inside content streams are not read | 6.2.8 | `declare_pdfa: true` |
| the PDF has no output intent, or a PDF/A one (/S /GTS_PDFA1) | the catalog's /OutputIntents. Without one, the embedder adds the sRGB intent. Next to another kind, e.g. a PDF/X intent, it adds none, since PDF/A requires all output intents to share one profile | 6.2.3 | `declare_pdfa: true` |
| /CreationDate and /ModDate in the Info dictionary are PDF dates | the Info dictionary. The XMP metadata written repeats its dates and cannot repeat one that is no date. veraPDF does not test this for PDF/A-3 | – | `declare_pdfa: true` |
| nothing is painted in DeviceCMYK unless the output intent is CMYK | what each page paints, the form XObjects it paints included, and the annotations' appearance streams: the k and K operators, colour spaces set with cs and CS, images, inline images and shadings; an Indexed colour space counts by its base. Not read: patterns, Type 3 glyphs, soft masks, and the alternate space of Separation and DeviceN. A DefaultCMYK colour space anywhere in the file turns the check off | 6.2.4.3 | `declare_pdfa: true` |
| no text shows the .notdef glyph | text in the same content streams, in a Type 0 font with Identity-H or Identity-V encoding, as Chrome writes it: its glyph is found through /CIDToGIDMap. Text in other fonts is not checked | 6.2.11.8 | `declare_pdfa: true` |
| every character shown has a glyph in its embedded font program | text in the same content streams, in a symbolic TrueType font without /Encoding, as Prawn writes it: a code the font program's (3,0) or (1,0) cmap maps to no glyph. Text in other fonts is not checked | 6.2.11.4.1 | `declare_pdfa: true` |

It also refuses a PDF that already has an attachment with the invoice's file name.

For a PDF you vouch for with `declare_pdfa: true`, nothing checks the following; `IncrementalEmbedder::NOT_CHECKED` lists them. You answer for them:

- every character shown has a glyph in its font, in fonts the glyph checks do not read
- colours beyond the DeviceCMYK check, e.g. DeviceRGB next to a CMYK output intent (ISO 19005-3, 6.2.4.3)
- transparency and blend modes
- inline images, but for their colour space
- the font dictionaries agree with their font programs, e.g. glyph widths
- every other rule of ISO 19005-3

CSS colours in Chrome and RGB colours in Prawn suit the sRGB output intent. The checks above reject what Prawn commonly gets wrong beyond that: CMYK colours and CMYK JPEGs, `text_annotation`, which writes no appearance stream, and characters missing from a font, e.g. in a customer's name; Prawn's `fallback_fonts` helps with those. Chrome draws such a character with the font's `.notdef` glyph when no installed font has it, so install fonts for the scripts your customers' names use.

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
