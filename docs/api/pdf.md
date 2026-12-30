---
outline: deep
---

# PDF Embedder / Extractor

Embed XML invoices into PDF/A-3 documents using Ghostscript, and read them back out of received PDFs. Loaded via `require "zugpferd/pdf"` (not included by default).

## Embedder

```ruby
require "zugpferd/pdf"

embedder = Zugpferd::PDF::Embedder.new
embedder.embed(
  pdf_path: "input.pdf",
  xml: xml_string,
  output_path: "output.pdf"
)
```

### `new(zugferd_ps_path: nil)`

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `zugferd_ps_path` | `String`, `Pathname` | `Zugpferd.configuration.zugferd_ps_path` | Path to Ghostscript's `zugferd.ps`, used as it is. Without one: Ghostscript's own copy on its search path, looked up once per process. See [zugferd.ps](/guide/pdf-embedding#zugferd-ps) |

`InMemoryEmbedder.new` takes the same parameter.

### `embed(pdf_path:, xml:, output_path:, profile: Profile::ZUGFERD_2_1_EN16931, xml_modified_at: Time.now) → String`

Converts a PDF to PDF/A-3 and embeds the given XML as an associated file.

**Parameters:**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `pdf_path` | `String` | (required) | Path to the input PDF |
| `xml` | `String` | (required) | XML content to embed (UBL or CII) |
| `output_path` | `String` | (required) | Path for the output PDF/A-3 file |
| `profile` | `Profile` | `Profile::ZUGFERD_2_1_EN16931` | The ZUGFeRD / Factur-X version and conformance level, one of `Profile::ALL`, see [Profile](#profile). Must match the invoice's CIUS — use `Profile::ZUGFERD_2_1_XRECHNUNG` for XRechnung invoices. |
| `xml_modified_at` | `Time` | `Time.now` | When the XML was last modified. Written as `ModDate` of the embedded file |

**Returns:** `String` — the `output_path`

**Raises:**

| Exception | When |
|-----------|------|
| `Zugpferd::PDF::Embedder::GhostscriptNotFound` | `gs` is not installed or not in PATH |
| `Zugpferd::PDF::EmbedError` | Ghostscript execution failed, or no `zugferd.ps` found |
| `ArgumentError` | A profile that is none of `Profile::ALL`, or input file not found |

## InMemoryEmbedder

Same as `Embedder`, but takes the input PDF in memory and returns the output PDF in memory, e.g. for Prawn's `render` and Rails' `send_data`.
It writes no temporary files: Ghostscript reads the XML and the PDF from stdin and writes the result to stdout.
Ghostscript is still required.

```ruby
require "zugpferd/pdf"

zugferd_pdf = Zugpferd::PDF::InMemoryEmbedder.new.embed(pdf: prawn_document.render, xml: xml_string)
send_data zugferd_pdf, type: "application/pdf"
```

### `embed(pdf:, xml:, profile: Profile::ZUGFERD_2_1_EN16931, xml_modified_at: Time.now) → String`

Converts a PDF to PDF/A-3 and embeds the given XML as an associated file.

**Parameters:**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `pdf` | `String`, `IO` | (required) | PDF content, or an IO that is read (e.g. `File`, `StringIO`) |
| `xml` | `String` | (required) | XML content to embed (UBL or CII) |
| `profile` | `Profile` | `Profile::ZUGFERD_2_1_EN16931` | As for `Embedder#embed` |
| `xml_modified_at` | `Time` | `Time.now` | As for `Embedder#embed` |

**Returns:** `String` — the PDF/A-3, binary encoded

**Raises:**

| Exception | When |
|-----------|------|
| `Zugpferd::PDF::InMemoryEmbedder::GhostscriptNotFound` | `gs` is not installed or not in PATH |
| `Zugpferd::PDF::EmbedError` | Ghostscript execution failed (e.g. the input is not a PDF), produced no PDF, or no `zugferd.ps` found |
| `ArgumentError` | A profile that is none of `Profile::ALL`; `xml_modified_at` is no `Time`; `pdf` is empty or neither a String nor an IO |

## Constants

### Profile

`Zugpferd::PDF::Profile` is a closed set: one constant per version and conformance level that exist, listed in `Profile::ALL`. `Profile.new`, `Profile[]` and `#with` are closed, so a profile that does not exist cannot be passed.

| Version | Constants |
|---------|-----------|
| ZUGFeRD 2.1 / Factur-X 1.0 | `ZUGFERD_2_1_MINIMUM`, `ZUGFERD_2_1_BASIC_WL`, `ZUGFERD_2_1_BASIC`, `ZUGFERD_2_1_EN16931`, `ZUGFERD_2_1_EXTENDED`, `ZUGFERD_2_1_XRECHNUNG` |
| ZUGFeRD 2.0 | `ZUGFERD_2_0_MINIMUM`, `ZUGFERD_2_0_BASIC_WL`, `ZUGFERD_2_0_BASIC`, `ZUGFERD_2_0_EN16931`, `ZUGFERD_2_0_EXTENDED`, `ZUGFERD_2_0_XRECHNUNG` |
| ZUGFeRD 1.0 | `ZUGFERD_1_0_BASIC`, `ZUGFERD_1_0_COMFORT`, `ZUGFERD_1_0_EXTENDED` |
| ZUGFeRD RC | `ZUGFERD_RC_BASIC`, `ZUGFERD_RC_COMFORT`, `ZUGFERD_RC_EXTENDED` |

Each has `version` and `conformance_level` as zugferd.ps reads them (`"2p1"`, `"EN 16931"`), and the values the PDF states, e.g. `file_name` (`"factur-x.xml"`).

## Exceptions

### `Zugpferd::PDF::Embedder::GhostscriptNotFound`

Inherits from `Zugpferd::PDF::EmbedError`. Raised when the `gs` binary cannot be found in PATH.

### `Zugpferd::PDF::EmbedError`

Inherits from `Zugpferd::Error`. The parent of every error an embedder raises when embedding fails, for `Embedder`, `InMemoryEmbedder` and `IncrementalEmbedder`, so one `rescue` keeps working when you switch embedders. Raised itself when Ghostscript returns a non-zero exit code, or when no `zugferd.ps` is found. A wrong argument raises `ArgumentError`, not `EmbedError`.

## IncrementalEmbedder

Experimental: its API may change. `Embedder` with Ghostscript is and will stay the more accurate way, and this class is not meant to catch up with it; it is for setups that cannot run Ghostscript. Embeds the XML without Ghostscript, as an incremental update: the input's bytes stay as they are, and nothing is converted or repaired. The PDF must declare PDF/A-2 or PDF/A-3, or you vouch for it with `declare_pdfa: true`; it then also adds XMP metadata, an sRGB output intent and a file identifier where they are missing. Needs the `pdf-reader` gem in your Gemfile; zugpferd does not install it. See [Without Ghostscript](/guide/pdf-embedding#without-ghostscript-experimental).

```ruby
require "zugpferd/pdf"

zugferd_pdf = Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: FerrumPdf.render_pdf(html: html), xml: xml, declare_pdfa: true)
```

### `embed(pdf:, xml:, profile: Profile::ZUGFERD_2_1_EN16931, declare_pdfa: false, xml_modified_at: Time.now) → String`

**Parameters:**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `pdf` | `String`, `IO` | (required) | PDF content, or an IO that is read |
| `xml` | `String` | (required) | XML content to embed (UBL or CII) |
| `profile` | `Profile` | `Profile::ZUGFERD_2_1_EN16931` | As for `Embedder#embed` |
| `declare_pdfa` | `Boolean` | `false` | `true` to vouch that a PDF which declares no PDF/A part meets PDF/A-3b. Ignored for a PDF that declares one |
| `xml_modified_at` | `Time` | `Time.now` | As for `Embedder#embed` |

**Returns:** `String` — the PDF/A-3, binary encoded

**Raises:**

| Exception | When |
|-----------|------|
| `Zugpferd::PDF::IncrementalEmbedder::NotPdfA` | Nobody vouches for the PDF, it declares PDF/A-1, or it breaks a rule checked exactly, e.g. a font that is not embedded with `declare_pdfa`. `#problems` lists what was found; each problem ends with its clause of ISO 19005-3, e.g. `(ISO 19005-3, 6.2.11.4.1)` |
| `Zugpferd::PDF::IncrementalEmbedder::Unsupported` | The PDF is encrypted, is not PDF 1.x, or has an `/EmbeddedFiles` name tree with `/Kids` |
| `Zugpferd::PDF::EmbedError` | The PDF is not readable, its XMP is not well-formed, or it already has an attachment with the invoice's file name. `NotPdfA`, `Unsupported` and `PdfReaderNotFound` inherit from it |
| `Zugpferd::PDF::IncrementalEmbedder::PdfReaderNotFound` | The `pdf-reader` gem is not installed |
| `ArgumentError` | A profile that is none of `Profile::ALL`; `xml_modified_at` is no `Time`; `pdf` is empty or neither a String nor an IO |

`IncrementalEmbedder::CHECKS` lists every check as an `Incremental::Check`, with `#clause`, `#rule`, `#scope` and `#applies` (`:always` or `:declare_pdfa`). `IncrementalEmbedder::NOT_CHECKED` lists what a PDF vouched for with `declare_pdfa: true` may still get wrong. The [guide](/guide/pdf-embedding#what-it-checks-and-what-it-does-not) shows both as a table.

## Extractor

Reads the embedded invoice XML from a hybrid PDF. Needs the `pdf-reader` gem in your Gemfile; zugpferd does not install it. See [PDF Extraction](/guide/pdf-extraction).

```ruby
require "zugpferd/pdf"

result = Zugpferd::PDF::Extractor.new.extract(pdf_path: "rechnung.pdf")
invoice = result.read
```

### `new(max_xml_bytes: 10_485_760, max_name_tree_depth: 32)`

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `max_xml_bytes` | `Integer` | `10_485_760` (10 MiB) | Largest decompressed attachment to accept |
| `max_name_tree_depth` | `Integer` | `32` | Deepest `EmbeddedFiles` name tree level to visit |

### `extract(pdf_path:) → Result`

Finds the attachment named `factur-x.xml`, `xrechnung.xml`, `zugferd-invoice.xml` or `ZUGFeRD-invoice.xml`, first in the catalog's `/AF` array, then in the `EmbeddedFiles` name tree. If more than one matches, it takes the one named in `fx:DocumentFileName` of the XMP metadata.

**Raises:**

| Exception | When |
|-----------|------|
| `Zugpferd::PDF::Extractor::PdfReaderNotFound` | the `pdf-reader` gem is not installed |
| `Zugpferd::PDF::Extractor::InvoiceNotFound` | no attachment has an invoice file name |
| `Zugpferd::PDF::Extractor::AmbiguousInvoice` | more than one attachment has one, and `fx:DocumentFileName` in the XMP metadata does not name exactly one of them |
| `Zugpferd::PDF::Extractor::LimitExceeded` | the attachment or the name tree passes a limit |
| `Zugpferd::PDF::Extractor::ExtractError` | the PDF cannot be read, or the attachment uses a filter other than `FlateDecode` |
| `ArgumentError` | the input file does not exist |

### `Result`

A frozen value object (`Data.define`): compared by value, with `to_h` and pattern matching, and without setters.

| Method | Returns |
|--------|---------|
| `xml` | `String` — the embedded XML, byte for byte |
| `filename` | `String` — e.g. `"factur-x.xml"` |
| `syntax` | `Zugpferd::SyntaxBinding::CII_D16B`, `SyntaxBinding::UBL_2_1`, or `nil` for any other root element and for XML that cannot be parsed |
| `read` | `Model::BillingDocument`, via `CII::Reader` or `UBL::Reader`; raises `UnsupportedSyntax` when `syntax` is `nil` (e.g. ZUGFeRD 1.0) |

### Exceptions

All inherit from `Zugpferd::Error`. `InvoiceNotFound`, `AmbiguousInvoice`, `LimitExceeded` and `UnsupportedSyntax` inherit from `Zugpferd::PDF::Extractor::ExtractError`.
