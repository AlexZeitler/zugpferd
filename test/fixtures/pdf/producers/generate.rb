# Makes the producer fixtures for Zugpferd::PDF::IncrementalEmbedder: the
# same one-page invoice from several PDF producers, and short pages that
# break one PDF/A rule each. See README.md.
#
# Runs in the image from docker/pdf-producers, which has every producer and
# the Liberation fonts (SIL OFL 1.1):
#
#   docker compose run --rm pdf-producers
require "prawn"
require "tmpdir"
require "zlib"

DIR = __dir__
FONTS = "/usr/share/fonts/truetype/liberation2"
SANS = File.join(FONTS, "LiberationSans-Regular.ttf")
SANS_BOLD = File.join(FONTS, "LiberationSans-Bold.ttf")

abort "Run this in the pdf-producers container: docker compose run --rm pdf-producers" unless File.exist?(SANS)

def run(*command)
  system(*command, exception: true, out: File::NULL, err: File::NULL)
end

def report(name)
  puts "#{name}: #{File.size(File.join(DIR, name))} bytes"
end

# An 8x8 RGB PNG, so that no image file needs a licence.
def png
  chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
  rows = ("\x00".b + ([51, 102, 153].pack("C*") * 8)) * 8
  "\x89PNG\r\n\x1A\n".b + chunk.("IHDR", [8, 8, 8, 2, 0, 0, 0].pack("NNCCCCC")) +
    chunk.("IDAT", Zlib::Deflate.deflate(rows)) + chunk.("IEND", "")
end

HTML = <<~HTML.freeze
  <!DOCTYPE html><html lang="de"><head><meta charset="utf-8"><title>Rechnung RE-2024-001</title>
  <style>
  body { font-family: "Liberation Sans"; font-size: 11pt; color: #222; }
  h1 { color: #336699; } th { background: #e8eef5; }
  table { border-collapse: collapse; width: 100%; } td, th { border: 1px solid #999; padding: 4px; }
  .muted { color: rgba(0, 0, 0, 0.5); }
  </style></head><body>
  <img src="logo.png" width="40">
  <h1>Rechnung RE-2024-001</h1>
  <p>Kunde: Müller &amp; Söhne GmbH – Straße 1, 12345 Köln</p>
  <table><tr><th>Pos</th><th>Artikel</th><th>Betrag</th></tr>
  <tr><td>1</td><td>Beratung</td><td>100,00 €</td></tr></table>
  <p class="muted">Summe: 119,00 € · <a href="https://example.com">example.com</a></p>
  </body></html>
HTML

FODT = <<~XML.freeze
  <?xml version="1.0" encoding="UTF-8"?>
  <office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
    xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0"
    xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"
    xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0"
    xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0"
    xmlns:xlink="http://www.w3.org/1999/xlink"
    office:version="1.3" office:mimetype="application/vnd.oasis.opendocument.text">
    <office:font-face-decls>
      <style:font-face style:name="Liberation Sans" svg:font-family="'Liberation Sans'"/>
    </office:font-face-decls>
    <office:styles>
      <style:default-style style:family="paragraph">
        <style:text-properties style:font-name="Liberation Sans" fo:font-size="11pt"/>
      </style:default-style>
      <style:style style:name="Standard" style:family="paragraph">
        <style:text-properties style:font-name="Liberation Sans"/>
      </style:style>
      <style:style style:name="Title" style:family="paragraph">
        <style:text-properties style:font-name="Liberation Sans" fo:font-size="18pt" fo:font-weight="bold"
          fo:color="#336699"/>
      </style:style>
    </office:styles>
    <office:body>
      <office:text>
        <text:p text:style-name="Title">Rechnung RE-2024-001</text:p>
        <text:p text:style-name="Standard">Kunde: Müller &amp; Söhne GmbH – Straße 1, 12345 Köln</text:p>
        <text:p text:style-name="Standard">Beratung: 100,00 €</text:p>
        <text:p text:style-name="Standard">Summe: 119,00 € · <text:a xlink:type="simple" xlink:href="https://example.com">example.com</text:a></text:p>
      </office:text>
    </office:body>
  </office:document>
XML

Dir.mktmpdir do |tmp|
  File.binwrite(File.join(tmp, "logo.png"), png)
  html = File.join(tmp, "invoice.html")
  File.write(html, HTML)

  # Prawn and Chromium declare no PDF/A: the incremental embedder takes them
  # only with declare_pdfa: true.
  #
  # prawn.pdf makes its link with link_annotation and F: 4, the Print flag
  # PDF/A requires. prawn-inline-link.pdf uses an inline link, for which
  # Prawn writes no /F, so the embedder rejects it.
  { "prawn.pdf" => :annotation, "prawn-inline-link.pdf" => :inline }.each do |name, link|
    pdf = Prawn::Document.new(info: { Title: "Rechnung RE-2024-001" }) do |doc|
      doc.font_families.update("Liberation Sans" => { normal: SANS, bold: SANS_BOLD })
      doc.font "Liberation Sans"
      doc.text "Rechnung RE-2024-001", size: 18, style: :bold
      doc.text "Kunde: Müller & Söhne GmbH – Straße 1, 12345 Köln"
      doc.image File.join(tmp, "logo.png"), width: 40
      if link == :inline
        doc.text "Summe: 119,00 € · <link href='https://example.com'>example.com</link>", inline_format: true
      else
        top = doc.bounds.absolute_bottom + doc.cursor
        doc.text "Summe: 119,00 € · example.com"
        left = doc.bounds.absolute_left + doc.width_of("Summe: 119,00 € · ")
        doc.link_annotation([left, top - doc.font.height, left + doc.width_of("example.com"), top],
          F: 4, Border: [0, 0, 0],
          A: { Type: :Action, S: :URI, URI: PDF::Core::LiteralString.new("https://example.com") })
      end
    end
    File.binwrite(File.join(DIR, name), pdf.render)
    report(name)
  end

  # Prawn output the embedder rejects with declare_pdfa: true, one rule
  # each: a CMYK colour, which Prawn sets with cs and scn; characters
  # Liberation Sans has no glyph for; and a note from text_annotation,
  # which has no appearance stream.
  {
    "prawn-cmyk.pdf" => ->(doc) {
      doc.fill_color 0, 100, 100, 0
      doc.text "Rechnung RE-2024-001"
    },
    "prawn-missing-glyph.pdf" => ->(doc) { doc.text "Kunde: 山田 GmbH" },
    "prawn-text-annotation.pdf" => ->(doc) {
      doc.text "Rechnung RE-2024-001"
      doc.text_annotation([100, 700, 120, 680], "Notiz", F: 4)
    },
  }.each do |name, content|
    pdf = Prawn::Document.new(info: { Title: "Rechnung RE-2024-001" }) do |doc|
      doc.font_families.update("Liberation Sans" => { normal: SANS })
      doc.font "Liberation Sans"
      content.call(doc)
    end
    File.binwrite(File.join(DIR, name), pdf.render)
    report(name)
  end

  # Chromium, as Grover and Ferrum use it. It runs as root here, which needs
  # --no-sandbox.
  chrome = File.join(DIR, "chrome.pdf")
  run("chromium", "--headless", "--no-sandbox", "--disable-gpu", "--no-pdf-header-footer",
    "--print-to-pdf=#{chrome}", "file://#{html}")
  report("chrome.pdf")

  # Chromium with characters no font in the image has a glyph for: it
  # draws them with the .notdef glyph of Liberation Sans.
  missing = File.join(tmp, "missing-glyph.html")
  File.write(missing, <<~HTML)
    <!DOCTYPE html><html lang="de"><head><meta charset="utf-8"><title>Rechnung RE-2024-001</title></head>
    <body style="font-family: 'Liberation Sans'"><p>Kunde: 山田 GmbH</p></body></html>
  HTML
  run("chromium", "--headless", "--no-sandbox", "--disable-gpu", "--no-pdf-header-footer",
    "--print-to-pdf=#{File.join(DIR, "chrome-missing-glyph.pdf")}", "file://#{missing}")
  report("chrome-missing-glyph.pdf")

  # LibreOffice, exported as PDF/A-3b. A flat ODT names the font in every
  # style; LibreOffice's HTML import would fall back to its default fonts.
  File.write(File.join(tmp, "invoice.fodt"), FODT)
  filter = 'pdf:writer_pdf_Export:{"SelectPdfVersion":{"type":"long","value":"3"}}'
  run("soffice", "--headless", "--convert-to", filter, "--outdir", tmp, File.join(tmp, "invoice.fodt"))
  libreoffice = File.join(DIR, "libreoffice-pdfa3.pdf")
  File.binwrite(libreoffice, File.binread(File.join(tmp, "invoice.pdf")))
  report("libreoffice-pdfa3.pdf")

  # qpdf, rewriting the LibreOffice PDF/A-3: xref stream and object streams,
  # the PDF 1.5 form the other producers here do not write. Without
  # --newline-before-endstream its streams break PDF/A (ISO 19005-3, 6.1.7.1).
  run("qpdf", "--object-streams=generate", "--newline-before-endstream", libreoffice,
    File.join(DIR, "qpdf-object-streams.pdf"))
  report("qpdf-object-streams.pdf")

  # Ghostscript, converting the Chromium file to PDF/A-2b. It declares the
  # PDF/A part as an XMP attribute, not an element. PDF/A needs an output
  # intent, which Ghostscript only writes from a PDFA_def.ps like this one.
  icc = Dir["/usr/share/ghostscript/*/iccprofiles/default_rgb.icc"].first
  pdfa_def = File.join(tmp, "PDFA_def.ps")
  File.write(pdfa_def, <<~PS)
    [/_objdef {icc_PDFA} /type /stream /OBJ pdfmark
    [{icc_PDFA} << /N 3 >> /PUT pdfmark
    [{icc_PDFA} (#{icc}) (r) file /PUT pdfmark
    [/_objdef {OutputIntent_PDFA} /type /dict /OBJ pdfmark
    [{OutputIntent_PDFA} << /Type /OutputIntent /S /GTS_PDFA1 /DestOutputProfile {icc_PDFA}
      /OutputConditionIdentifier (sRGB) >> /PUT pdfmark
    [{Catalog} << /OutputIntents [ {OutputIntent_PDFA} ] >> /PUT pdfmark
  PS
  run("gs", "-q", "-dBATCH", "-dNOPAUSE", "-dPDFA=2", "-dPDFACompatibilityPolicy=1",
    "-sColorConversionStrategy=RGB", "-sDEVICE=pdfwrite", "--permit-file-read=#{icc}",
    "-sOutputFile=#{File.join(DIR, "ghostscript-pdfa2.pdf")}", pdfa_def, chrome)
  report("ghostscript-pdfa2.pdf")
end
