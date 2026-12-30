require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"
require "minitest/mock"
require "tmpdir"

# Needs no Ghostscript and no validator: the output is read back with
# pdf-reader and the Extractor. test/integration validates it.
class IncrementalEmbedderTest < Minitest::Test
  FIXTURES = File.expand_path("../../fixtures", __dir__)
  PRODUCERS = File.join(FIXTURES, "pdf/producers")
  XML = File.binread(File.join(FIXTURES, "cii/invoice.xml"))
  # The producer fixtures that declare PDF/A-2 or PDF/A-3.
  DECLARED = %w[libreoffice-pdfa3.pdf qpdf-object-streams.pdf ghostscript-pdfa2.pdf].freeze
  NO_DECLARATION = "the PDF declares no PDF/A part. If you vouch that it meets PDF/A-3b, pass declare_pdfa: true"

  def setup
    @embedder = Zugpferd::PDF::IncrementalEmbedder.new
  end

  # --- PDF/A input ---

  DECLARED.each do |fixture|
    define_method("test_embeds_into_#{fixture.delete_suffix(".pdf").tr("-", "_")}") do
      input = File.binread(File.join(PRODUCERS, fixture))
      output = @embedder.embed(pdf: input, xml: XML)

      assert output.start_with?(input), "the input bytes must stay as they are"
      assert_equal Encoding::BINARY, output.encoding
      result = extract(output)
      assert_equal "factur-x.xml", result.filename
      assert_equal XML, result.xml

      objects = objects(output)
      catalog = objects.deref_hash(objects.trailer[:Root])
      assert_equal 1, objects.deref_array(catalog[:AF]).size
      assert_includes objects.deref_stream(catalog[:Metadata]).unfiltered_data, "<fx:DocumentFileName>factur-x.xml"
      input_objects = objects(input)
      assert_equal input_objects.deref_hash(input_objects.trailer[:Root])[:OutputIntents], catalog[:OutputIntents]
    end
  end

  def test_writes_an_xref_stream_after_an_xref_stream
    output = embed_fixture("qpdf-object-streams.pdf")
    startxref = output[/startxref\s+(\d+)\s+%%EOF\s*\z/, 1].to_i

    assert_match(%r{\A\d+ 0 obj\n<<.*/Type /XRef}, output.byteslice(startxref, 200))
  end

  # ISO 32000-1, 14.4: the first element identifies the file, the second
  # its version.
  def test_keeps_the_first_file_identifier_and_writes_a_new_second
    input = File.binread(File.join(PRODUCERS, "ghostscript-pdfa2.pdf"))
    before = objects(input).trailer
    after = objects(@embedder.embed(pdf: input, xml: XML)).trailer

    refute_nil before[:ID]
    assert_equal before[:ID].first, after[:ID].first
    refute_equal before[:ID].last, after[:ID].last
    assert_equal 16, after[:ID].last.bytesize
    assert_equal before[:Info], after[:Info]
  end

  def test_second_file_identifier_follows_the_content
    input = File.binread(File.join(PRODUCERS, "libreoffice-pdfa3.pdf"))
    at = Time.new(2024, 6, 15, 12, 30, 45, "+02:00")
    second = ->(**options) { objects(@embedder.embed(pdf: input, xml: XML, xml_modified_at: at, **options)).trailer[:ID].last }

    assert_equal second.call, second.call
    refute_equal second.call, second.call(profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG)
  end

  def test_writes_both_file_identifiers_for_a_pdf_without_one
    input = File.binread(File.join(PRODUCERS, "chrome.pdf"))
    assert_nil objects(input).trailer[:ID]

    first, second = objects(@embedder.embed(pdf: input, xml: XML, declare_pdfa: true)).trailer[:ID]
    assert_equal Digest::MD5.digest(input), first
    refute_equal first, second
  end

  # ISO 32000-1, 7.5.6: the trailer of an update repeats every entry of
  # the previous one but /Prev.
  def test_repeats_the_previous_trailer
    pdf = PdfBuilder.new
    info = pdf.add("<< /Producer (Test) >>")
    input = pdf.render_pdfa(trailer: "/Info #{info} /ID [<0102> <0304>] /Custom (kept)")
    trailer = objects(@embedder.embed(pdf: input, xml: XML)).trailer

    assert_equal "kept", trailer[:Custom]
    assert_equal info, "#{trailer[:Info].id} #{trailer[:Info].gen} R"
    assert_equal "\x01\x02".b, trailer[:ID].first
  end

  def test_repeats_the_previous_trailer_of_an_xref_stream
    input = File.binread(File.join(PRODUCERS, "qpdf-object-streams.pdf"))
    before = objects(input).trailer
    after = objects(@embedder.embed(pdf: input, xml: XML)).trailer

    assert_equal before.except(:Prev, :Size, :ID).keys.sort, after.except(:Prev, :Size, :ID).keys.sort
    assert_equal before[:Info], after[:Info]
  end

  def test_writes_the_metadata_for_the_profile
    output = embed_fixture("libreoffice-pdfa3.pdf", profile: Zugpferd::PDF::Profile::ZUGFERD_2_0_XRECHNUNG)
    objects = objects(output)
    xmp = objects.deref_stream(objects.deref_hash(objects.trailer[:Root])[:Metadata]).unfiltered_data

    assert_includes xmp, "<zf:DocumentFileName>xrechnung.xml</zf:DocumentFileName>"
    assert_equal "xrechnung.xml", extract(output).filename
  end

  def test_raises_pdfa_2_to_pdfa_3
    output = @embedder.embed(pdf: PdfBuilder.new.render_pdfa(part: 2, conformance: "U"), xml: XML)
    objects = objects(output)
    xmp = Zugpferd::PDF::Incremental::XmpPacket.new(
      objects.deref_stream(objects.deref_hash(objects.trailer[:Root])[:Metadata]).unfiltered_data
    )

    assert_equal 3, xmp.declaration.part
    assert_equal "U", xmp.declaration.conformance
  end

  # --- Input without a PDF/A-2 or PDF/A-3 declaration ---

  %w[prawn.pdf chrome.pdf].each do |fixture|
    define_method("test_rejects_#{fixture.delete_suffix(".pdf")}_output_without_a_declaration") do
      error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) { embed_fixture(fixture) }

      assert_equal [NO_DECLARATION], error.problems
      assert_includes error.message, "Zugpferd::PDF::Embedder"
    end
  end

  def test_rejects_xmp_without_a_declaration
    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: PdfBuilder.new.render_pdfa(part: nil), xml: XML)
    end
    assert_equal [NO_DECLARATION], error.problems
  end

  def test_rejects_pdfa_1
    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: PdfBuilder.new.render_pdfa(part: 1), xml: XML)
    end
    assert_match(%r{declares PDF/A-1}, error.message)
  end

  # --- declare_pdfa: the caller vouches for the PDF ---

  def test_declares_a_chrome_pdf_as_pdfa_3b
    input = File.binread(File.join(PRODUCERS, "chrome.pdf"))
    output = @embedder.embed(pdf: input, xml: XML, declare_pdfa: true)

    assert output.start_with?(input)
    assert_equal XML, extract(output).xml
    objects = objects(output)
    catalog = objects.deref_hash(objects.trailer[:Root])
    xmp = objects.deref_stream(catalog[:Metadata]).unfiltered_data
    declaration = Zugpferd::PDF::Incremental::XmpPacket.new(xmp).declaration
    assert_equal [3, "B"], [declaration.part, declaration.conformance]
    assert_includes xmp, "<pdf:Producer>Skia/PDF"
    assert_equal :GTS_PDFA1, objects.deref_hash(objects.deref_array(catalog[:OutputIntents]).first)[:S]
    assert_equal 2, objects.trailer[:ID].size
  end

  # The ICC's freely licensed profile, not Ghostscript's AGPL default_rgb.icc.
  def test_adds_the_icc_srgb_profile_as_output_intent
    objects = objects(embed_fixture("chrome.pdf", declare_pdfa: true))
    intent = objects.deref_hash(objects.deref_array(objects.deref_hash(objects.trailer[:Root])[:OutputIntents]).first)

    assert_equal "sRGB IEC61966-2.1", intent[:Info]
    assert_equal File.binread(Zugpferd::PDF::BaseEmbedder::SRGB_PROFILE_PATH),
      objects.deref_stream(intent[:DestOutputProfile]).unfiltered_data
  end

  def test_declares_a_prawn_pdf_whose_link_has_the_print_flag
    assert_equal XML, extract(embed_fixture("prawn.pdf", declare_pdfa: true)).xml
  end

  def test_rejects_a_prawn_inline_link_instead_of_repairing_it
    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      embed_fixture("prawn-inline-link.pdf", declare_pdfa: true)
    end

    assert_equal 1, error.problems.size
    assert_match(/page 1: Link annotation needs \/F with the Print flag/, error.problems.first)
  end

  # Producer output that veraPDF rejects on one rule, the one the check
  # names. generate.rb says how each is made.
  {
    "prawn-cmyk.pdf" => ["6.2.4.3", /page 1: cs operator uses DeviceCMYK, which needs a CMYK output intent/],
    "prawn-missing-glyph.pdf" => ["6.2.11.4.1", /page 1: text in font \w+\+LiberationSans shows a character its font program has no glyph for/],
    "prawn-text-annotation.pdf" => ["6.3.3", %r{page 1: Text annotation has no appearance stream \(/AP\)}],
    "chrome-missing-glyph.pdf" => ["6.2.11.8", /page 1: text in font \w+\+LiberationSans shows the \.notdef glyph/]
  }.each do |fixture, (clause, message)|
    define_method("test_rejects_#{fixture.delete_suffix(".pdf").tr("-", "_")}") do
      error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
        embed_fixture(fixture, declare_pdfa: true)
      end

      assert_equal 1, error.problems.size, error.problems.join("\n")
      assert_match(message, error.problems.first)
      assert_match(/\(ISO 19005-3, #{Regexp.escape(clause)}\)\z/, error.problems.first)
    end
  end

  def test_keeps_existing_xmp_when_declaring
    output = @embedder.embed(pdf: PdfBuilder.new.render_pdfa(part: nil), xml: XML, declare_pdfa: true)
    objects = objects(output)
    xmp = objects.deref_stream(objects.deref_hash(objects.trailer[:Root])[:Metadata]).unfiltered_data

    assert_equal 3, Zugpferd::PDF::Incremental::XmpPacket.new(xmp).declaration.part
    assert_includes xmp, "Rechnung"
  end

  def test_ignores_the_flag_for_a_declared_pdf
    input = File.binread(File.join(PRODUCERS, "libreoffice-pdfa3.pdf"))
    plain = objects(@embedder.embed(pdf: input, xml: XML))
    flagged = objects(@embedder.embed(pdf: input, xml: XML, declare_pdfa: true))

    assert_equal plain.deref_hash(plain.trailer[:Root])[:OutputIntents],
      flagged.deref_hash(flagged.trailer[:Root])[:OutputIntents]
  end

  def test_does_not_declare_over_pdfa_1
    assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: PdfBuilder.new.render_pdfa(part: 1), xml: XML, declare_pdfa: true)
    end
  end

  def test_rejects_a_font_that_is_not_embedded_when_the_caller_vouches
    pdf = PdfBuilder.new
    font = pdf.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_page(resources: "<< /Font << /F1 #{font} >> >>"), xml: XML, declare_pdfa: true)
    end
    assert_match(/font Helvetica is not embedded/, error.problems.first)
  end

  def test_each_problem_names_its_clause
    pdf = PdfBuilder.new
    font = pdf.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    image = pdf.stream("/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray " \
                       "/BitsPerComponent 8 /Interpolate true", "\x80")
    link = pdf.add("<< /Type /Annot /Subtype /Link /Rect [0 0 10 10] >>")
    note = pdf.add("<< /Type /Annot /Subtype /Text /Rect [0 0 10 10] /F 4 >>")
    input = pdf.render_page(content: "0 0 0 1 k", resources: "<< /Font << /F1 #{font} >> /XObject << /Im1 #{image} >> >>",
      page: "/Annots [#{link} #{note}]", catalog: "/OpenAction << /S /Launch /F (x.exe) >>")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: input, xml: XML, declare_pdfa: true)
    end
    clauses = error.problems.map { |problem| problem[/\(ISO 19005-3, ([\d.]+)\)\z/, 1] }
    assert_equal %w[6.2.11.4.1 6.2.4.3 6.2.8 6.3.2 6.3.3 6.5.1], clauses.compact.sort, error.problems.join("\n")
    assert_equal error.problems.size, clauses.compact.size, "every problem names its clause"
  end

  def test_rejects_an_info_date_the_xmp_cannot_repeat
    pdf = PdfBuilder.new
    info = pdf.add("<< /Producer (Test) /CreationDate (yesterday) >>")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_page(trailer: "/Info #{info}"), xml: XML, declare_pdfa: true)
    end
    # No clause: veraPDF does not test this for PDF/A-3, so none is cited.
    assert_equal ['Info /CreationDate: "yesterday" is no PDF date, so the XMP metadata cannot repeat it'], error.problems
  end

  # PDF/A requires all output intents to share one profile, so the sRGB
  # intent cannot join a PDF/X one.
  def test_rejects_an_output_intent_that_is_no_pdfa_intent
    pdf = PdfBuilder.new
    intent = pdf.add("<< /Type /OutputIntent /S /GTS_PDFX /OutputConditionIdentifier (FOGRA39) >>")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_page(catalog: "/OutputIntents [#{intent}]"), xml: XML, declare_pdfa: true)
    end
    assert_equal ["catalog /OutputIntents: output intent :GTS_PDFX is no PDF/A intent, and an sRGB one cannot " \
                  "be added next to it (ISO 19005-3, 6.2.3)"], error.problems
  end

  def test_keeps_a_pdfa_output_intent_and_adds_none
    pdf = PdfBuilder.new
    intent = pdf.add("<< /Type /OutputIntent /S /GTS_PDFA1 /OutputConditionIdentifier (sRGB) >>")
    output = @embedder.embed(pdf: pdf.render_page(catalog: "/OutputIntents [#{intent}]"), xml: XML, declare_pdfa: true)

    objects = PDF::Reader::ObjectHash.new(StringIO.new(output))
    intents = objects.deref_array(objects.deref_hash(objects.trailer[:Root])[:OutputIntents])
    assert_equal [intent], intents.map { |ref| "#{ref.id} #{ref.gen} R" }
  end

  # The embedder adds the sRGB intent, which does not cover CMYK.
  def test_rejects_cmyk_when_the_caller_vouches
    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: PdfBuilder.new.render_page(content: "0 0 0 1 k 0 0 10 10 re f"), xml: XML, declare_pdfa: true)
    end
    assert_equal ["page 1: k operator uses DeviceCMYK, which needs a CMYK output intent (in Prawn: give colours as " \
                  "RGB hex) (ISO 19005-3, 6.2.4.3)"], error.problems
  end

  def test_accepts_cmyk_next_to_a_cmyk_pdfa_output_intent
    pdf = PdfBuilder.new
    profile = pdf.stream("/N 4", "#{"\x00" * 16}CMYK#{"\x00" * 108}".b) # only the ICC header is read
    intent = pdf.add("<< /Type /OutputIntent /S /GTS_PDFA1 /OutputConditionIdentifier (FOGRA39) " \
                     "/DestOutputProfile #{profile} >>")
    input = pdf.render_page(content: "0 0 0 1 k 0 0 10 10 re f", catalog: "/OutputIntents [#{intent}]")

    assert_equal XML, extract(@embedder.embed(pdf: input, xml: XML, declare_pdfa: true)).xml
  end

  def test_checks_content_only_when_the_caller_vouches
    input = PdfBuilder.new.render_pdfa(content: "0 0 0 1 k 0 0 10 10 re f")

    assert_equal XML, extract(@embedder.embed(pdf: input, xml: XML)).xml
  end

  def test_checks_an_attachment_written_inline
    pdf = PdfBuilder.new
    file = pdf.stream("/Type /EmbeddedFile /Subtype /text#2Fxml", "<x/>")
    names = "/Names << /EmbeddedFiles << /Names [(notes.xml) << /Type /Filespec /F (notes.xml) /EF << /F #{file} >> >>] >> >>"

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_pdfa(catalog: names), xml: XML)
    end
    assert_includes error.problems, "attachment notes.xml: is not listed in an /AF array (ISO 19005-3, 6.8)"
  end

  def test_checks_annotation_flags_only_when_the_caller_vouches
    pdf = PdfBuilder.new
    link = pdf.add("<< /Type /Annot /Subtype /Link /Rect [0 0 10 10] >>")

    # The producer vouches for a declared PDF, its flags included.
    assert_equal XML, extract(@embedder.embed(pdf: pdf.render_pdfa(page: "/Annots [#{link}]"), xml: XML)).xml
  end

  # --- Attachments the input already has ---

  def test_keeps_an_attachment_that_follows_pdfa_3
    pdf = PdfBuilder.new
    other = pdf.attachment("<other/>", uf: "a-notes.xml", f: "a-notes.xml")
    tree = pdf.name_tree([["a-notes.xml", other]])
    output = @embedder.embed(pdf: pdf.render_pdfa(catalog: "/Names << /EmbeddedFiles #{tree} >> /AF [#{other}]"), xml: XML)

    objects = objects(output)
    catalog = objects.deref_hash(objects.trailer[:Root])
    names = objects.deref_hash(objects.deref_hash(catalog[:Names])[:EmbeddedFiles])[:Names]
    assert_equal ["a-notes.xml", "factur-x.xml"], objects.deref_array(names).each_slice(2).map(&:first)
    assert_equal 2, objects.deref_array(catalog[:AF]).size
  end

  def test_rejects_an_attachment_no_af_array_lists
    pdf = PdfBuilder.new
    other = pdf.attachment("<other/>", uf: "notes.xml", f: "notes.xml")
    tree = pdf.name_tree([["notes.xml", other]])

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_pdfa(catalog: "/Names << /EmbeddedFiles #{tree} >>"), xml: XML)
    end
    assert_equal ["attachment notes.xml: is not listed in an /AF array (ISO 19005-3, 6.8)"], error.problems
  end

  def test_names_every_rule_an_attachment_breaks
    pdf = PdfBuilder.new
    file = pdf.stream("", "<other/>")
    spec = pdf.add("<< /Type /Filespec /F (notes.xml) /EF << /F #{file} >> >>")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::NotPdfA) do
      @embedder.embed(pdf: pdf.render_pdfa(catalog: "/AF [#{spec}]"), xml: XML)
    end
    assert_equal ["attachment notes.xml: file specification has no /UF (ISO 19005-3, 6.8)",
      "attachment notes.xml: file specification has no /AFRelationship (ISO 19005-3, 6.8)",
      "attachment notes.xml: embedded file has no MIME type (/Subtype) (ISO 19005-3, 6.8)"], error.problems
  end

  def test_refuses_to_embed_a_second_invoice
    output = embed_fixture("libreoffice-pdfa3.pdf")

    error = assert_raises(Zugpferd::PDF::EmbedError) { @embedder.embed(pdf: output, xml: XML) }
    assert_match(/already has/, error.message)
  end

  # --- Inputs ---

  def test_reads_an_io
    input = File.binread(File.join(PRODUCERS, "libreoffice-pdfa3.pdf"))

    assert_equal XML, extract(@embedder.embed(pdf: StringIO.new(input), xml: XML)).xml
  end

  def test_rejects_a_pdf_that_is_neither_a_string_nor_an_io
    assert_raises(ArgumentError) { @embedder.embed(pdf: 42, xml: XML) }
  end

  def test_rejects_empty_input
    assert_raises(ArgumentError) { @embedder.embed(pdf: "", xml: XML) }
    assert_raises(ArgumentError) { @embedder.embed(pdf: StringIO.new, xml: XML) }
  end

  def test_rejects_input_that_is_not_a_pdf
    error = assert_raises(Zugpferd::PDF::EmbedError) do
      @embedder.embed(pdf: "%!PS\nshowpage\n", xml: XML)
    end
    assert_match(/not a PDF/, error.message)
  end

  def test_rejects_pdf_2_0
    input = PdfBuilder.new.render_pdfa.sub("%PDF-1.7", "%PDF-2.0")

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::Unsupported) { @embedder.embed(pdf: input, xml: XML) }
    assert_match(/PDF 1\.x/, error.message)
    assert_match(/\(ISO 19005-3, 6\.1\.2\)\z/, error.message)
  end

  def test_rejects_a_truncated_pdf
    input = File.binread(File.join(PRODUCERS, "libreoffice-pdfa3.pdf"))

    assert_raises(Zugpferd::PDF::EmbedError) do
      @embedder.embed(pdf: input.byteslice(0, input.bytesize / 2), xml: XML)
    end
  end

  def test_rejects_an_encrypted_pdf
    owner = "<#{"00" * 32}>"
    encrypt = "/Encrypt << /Filter /Standard /V 1 /R 2 /O #{owner} /U #{owner} /P -4 >> /ID [<00> <00>]"
    input = PdfBuilder.new.render_pdfa(trailer: encrypt)

    error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::Unsupported) { @embedder.embed(pdf: input, xml: XML) }
    assert_match(/encrypted \(ISO 19005-3, 6\.1\.3\)\z/, error.message)
  end

  def test_writes_the_given_modification_date
    output = embed_fixture("libreoffice-pdfa3.pdf", xml_modified_at: Time.new(2024, 6, 15, 12, 30, 45, "+02:00"))
    objects = objects(output)
    file = objects.values.find { |object| object.is_a?(PDF::Reader::Stream) && object.hash[:Type] == :EmbeddedFile }

    assert_equal "D:20240615123045+02'00'", objects.deref_hash(file.hash[:Params])[:ModDate]
  end

  def test_raises_on_a_modification_date_that_is_no_time
    [nil, Date.new(2024, 6, 15), "2024-06-15"].each do |xml_modified_at|
      error = assert_raises(ArgumentError) { @embedder.embed(pdf: 42, xml: XML, xml_modified_at: xml_modified_at) }
      assert_match(/xml_modified_at must be a Time, got #{xml_modified_at.class}/, error.message)
    end
  end

  def test_checks_the_profile_before_reading_the_pdf
    error = assert_raises(ArgumentError) { @embedder.embed(pdf: 42, xml: XML, profile: "2p1") }
    assert_match(/profile must be one of/, error.message)
  end

  def test_names_the_gem_when_pdf_reader_is_missing
    @embedder.stub(:require, ->(_name) { raise LoadError }) do
      error = assert_raises(Zugpferd::PDF::IncrementalEmbedder::PdfReaderNotFound) do
        embed_fixture("libreoffice-pdfa3.pdf")
      end
      assert_includes error.message, 'gem "pdf-reader", "~> 2.16"'
    end
  end

  private

  def embed_fixture(name, **options)
    @embedder.embed(pdf: File.binread(File.join(PRODUCERS, name)), xml: XML, **options)
  end

  def objects(bytes)
    PDF::Reader::ObjectHash.new(StringIO.new(bytes))
  end

  def extract(bytes)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")
      File.binwrite(path, bytes)
      Zugpferd::PDF::Extractor.new.extract(pdf_path: path)
    end
  end
end
