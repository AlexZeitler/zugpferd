require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalContentStreamsTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental
  PRAWN = File.expand_path("../../../fixtures/pdf/producers/prawn.pdf", __dir__)
  CMYK = "uses DeviceCMYK, which needs a CMYK output intent"

  # --- DeviceCMYK (ISO 19005-3, 6.2.4.3) ---

  def test_accepts_rgb_and_gray
    assert_empty problems(PdfBuilder.new.render_page(content: "1 0 0 rg 0 0 1 RG 0.5 g 0 0 10 10 re f"))
  end

  # Prawn writes k for a colour given as four numbers.
  def test_finds_the_cmyk_operators
    assert_equal ["page 1: k operator #{CMYK} (in Prawn: give colours as RGB hex) (ISO 19005-3, 6.2.4.3)",
                  "page 1: K operator #{CMYK} (in Prawn: give colours as RGB hex) (ISO 19005-3, 6.2.4.3)"],
      problems(PdfBuilder.new.render_page(content: "0 0 0 1 k 0 1 0 0 K 0 0 10 10 re B"))
  end

  # Prawn sets a CMYK colour with cs and scn.
  def test_finds_the_cmyk_colour_space_set_by_operator
    assert_equal ["page 1: cs operator #{CMYK} (in Prawn: give colours as RGB hex) (ISO 19005-3, 6.2.4.3)",
                  "page 1: CS operator #{CMYK} (in Prawn: give colours as RGB hex) (ISO 19005-3, 6.2.4.3)"],
      problems(PdfBuilder.new.render_page(content: "/DeviceCMYK cs 0 1 1 0 scn /DeviceCMYK CS"))
  end

  def test_finds_an_indexed_colour_space_with_a_cmyk_base
    resources = "<< /ColorSpace << /CS0 [/Indexed /DeviceCMYK 0 <00000000>] >> >>"

    assert_match(%r{colour space /CS0 #{CMYK}}, problems(PdfBuilder.new.render_page(content: "/CS0 cs", resources: resources)).first)
  end

  def test_accepts_an_icc_based_colour_space_with_four_components
    pdf = PdfBuilder.new
    profile = pdf.stream("/N 4", "not a real profile")

    assert_empty problems(pdf.render_page(content: "/CS0 cs", resources: "<< /ColorSpace << /CS0 [/ICCBased #{profile}] >> >>"))
  end

  # Prawn embeds a CMYK JPEG as it is.
  def test_finds_a_cmyk_image_that_is_painted
    pdf = PdfBuilder.new
    image = cmyk_image(pdf)

    assert_equal ["page 1: image /Im1 #{CMYK} (in Prawn: convert CMYK JPEGs to RGB) (ISO 19005-3, 6.2.4.3)"],
      problems(pdf.render_page(content: "/Im1 Do", resources: "<< /XObject << /Im1 #{image} >> >>"))
  end

  def test_ignores_a_cmyk_image_that_is_not_painted
    pdf = PdfBuilder.new
    image = cmyk_image(pdf)

    assert_empty problems(pdf.render_page(resources: "<< /XObject << /Im1 #{image} >> >>"))
  end

  def test_finds_cmyk_inside_a_form_xobject
    pdf = PdfBuilder.new
    image = cmyk_image(pdf)
    form = pdf.stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << /XObject << /Im2 #{image} >> >>",
      "/Im2 Do 0 0 0 1 k")

    assert_equal 2, problems(pdf.render_page(content: "/Fm1 Do", resources: "<< /XObject << /Fm1 #{form} >> >>")).size
  end

  def test_survives_a_form_that_paints_itself
    pdf = PdfBuilder.new
    number = pdf.reserve
    pdf.set(number, "<< /Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << /XObject << /Fm1 #{number} 0 R >> >> " \
                    "/Length 7 >>\nstream\n/Fm1 Do\nendstream")

    assert_empty problems(pdf.render_page(content: "/Fm1 Do", resources: "<< /XObject << /Fm1 #{number} 0 R >> >>"))
  end

  def test_finds_a_cmyk_shading
    resources = "<< /Shading << /Sh0 << /ShadingType 2 /ColorSpace /DeviceCMYK /Coords [0 0 1 0] " \
                "/Function << /FunctionType 2 /Domain [0 1] /N 1 /C0 [0 0 0 0] /C1 [0 0 0 1] >> >> >> >>"

    assert_match(%r{shading /Sh0 #{CMYK}}, problems(PdfBuilder.new.render_page(content: "/Sh0 sh", resources: resources)).first)
  end

  def test_finds_a_cmyk_inline_image
    content = "BI /W 1 /H 1 /CS /CMYK /BPC 8 ID \x00\x00\x00\xFF EI"

    assert_match(/inline image #{CMYK}/, problems(PdfBuilder.new.render_page(content: content)).first)
  end

  def test_finds_cmyk_in_an_appearance_stream
    pdf = PdfBuilder.new
    appearance = pdf.stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10]", "0 0 0 1 k 0 0 10 10 re f")
    annotation = pdf.add("<< /Type /Annot /Subtype /Square /Rect [0 0 10 10] /F 4 /AP << /N #{appearance} >> >>")

    assert_match(/\Apage 1, Square annotation: k operator #{CMYK}/,
      problems(pdf.render_page(page: "/Annots [#{annotation}]")).first)
  end

  def test_accepts_cmyk_next_to_a_cmyk_output_intent
    assert_empty problems(PdfBuilder.new.render_page(content: "0 0 0 1 k"), cmyk_allowed: true)
  end

  def test_accepts_cmyk_where_the_file_defines_default_cmyk
    pdf = PdfBuilder.new
    profile = pdf.stream("/N 4", "not a real profile")
    resources = "<< /ColorSpace << /DefaultCMYK [/ICCBased #{profile}] >> >>"

    assert_empty problems(pdf.render_page(content: "0 0 0 1 k", resources: resources))
  end

  # --- Glyph 0: .notdef (ISO 19005-3, 6.2.11.8), or no glyph (6.2.11.4.1) ---

  # As Chrome writes it: Type 0, Identity-H, CIDToGIDMap /Identity.
  def test_finds_notdef_in_a_composite_font
    assert_empty composite_problems("<00240025> Tj")
    assert_equal ["page 1: text in font Test shows the .notdef glyph, e.g. for a character the font has no glyph for " \
                  "(in Chrome: install a font that has it) (ISO 19005-3, 6.2.11.8)"], composite_problems("[<0024> -20 <0000>] TJ")
  end

  def test_finds_notdef_with_each_text_operator
    ["<0000> '", "0 0 <0000> \""].each { |text| assert_equal 1, composite_problems(text).size, text }
  end

  def test_reads_a_cid_to_gid_map_stream
    map = ->(pdf) { "/CIDToGIDMap #{pdf.stream("", "\x00\x00\x00\x00\x00\x05".b)}" } # CID 1 => glyph 0, CID 2 => 5

    assert_equal 1, composite_problems("<0001> Tj", map: map).size
    assert_empty composite_problems("<0002> Tj", map: map)
  end

  def test_takes_a_cid_beyond_the_map_as_unknown
    assert_empty composite_problems("<0009> Tj", map: ->(pdf) { "/CIDToGIDMap #{pdf.stream("", "\x00\x05".b)}" })
  end

  def test_finds_notdef_in_a_cff_composite_font
    assert_equal 1, composite_problems("<0000> Tj", subtype: "CIDFontType0", map: ->(_pdf) { "" }).size
  end

  # As Prawn writes it: a symbolic TrueType subset without /Encoding,
  # whose (1,0) cmap maps a code it has no glyph for to glyph 0. veraPDF
  # takes that as a glyph the font lacks, not as .notdef.
  def test_finds_a_missing_glyph_in_a_symbolic_truetype_font
    assert_empty prawn_font_problems("( )") # code 32: the space, glyph 1
    assert_equal ["page 1: text in font Test shows a character its font program has no glyph for (in Prawn: " \
                  "fallback_fonts) (ISO 19005-3, 6.2.11.4.1)"], prawn_font_problems("(!)") # code 33: not in the subset
  end

  def test_does_not_check_a_truetype_font_with_an_encoding
    assert_empty prawn_font_problems("(!)", entries: "/Encoding /WinAnsiEncoding")
  end

  def test_does_not_check_a_font_program_it_cannot_read
    assert_empty prawn_font_problems("(!)", program: "not a font")
  end

  def test_keeps_the_font_across_save_and_restore
    assert_equal 1, composite_problems("q /F2 12 Tf Q <0000> Tj").size
  end

  def test_does_not_check_text_in_other_fonts
    resources = "<< /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >>"

    assert_empty problems(PdfBuilder.new.render_page(content: "BT /F1 12 Tf <00> Tj ET", resources: resources))
  end

  # --- The producer fixtures pass ---

  %w[chrome.pdf prawn.pdf].each do |fixture|
    define_method("test_finds_nothing_in_#{fixture.delete_suffix(".pdf")}") do
      assert_empty problems(File.binread(File.join(File.dirname(PRAWN), fixture)))
    end
  end

  private

  def problems(bytes, cmyk_allowed: false)
    Incremental::ContentStreams.new(Incremental::Source.new(bytes), cmyk_allowed: cmyk_allowed).problems
  end

  def cmyk_image(pdf)
    pdf.stream("/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceCMYK /BitsPerComponent 8",
      "\x00\x00\x00\xFF")
  end

  # Shows text with a composite font as Chrome writes it. The font program
  # is not a real one: a composite font is looked up without it.
  def composite_problems(text, subtype: "CIDFontType2", map: ->(_pdf) { "/CIDToGIDMap /Identity" })
    pdf = PdfBuilder.new
    file = pdf.stream("", "fake")
    descriptor = pdf.add("<< /Type /FontDescriptor /FontName /Test /Flags 4 /FontFile2 #{file} >>")
    descendant = pdf.add("<< /Type /Font /Subtype /#{subtype} /BaseFont /Test /FontDescriptor #{descriptor} " \
                         "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> #{map.call(pdf)} >>")
    font = pdf.add("<< /Type /Font /Subtype /Type0 /BaseFont /Test /Encoding /Identity-H /DescendantFonts [#{descendant}] >>")
    problems(pdf.render_page(content: "BT /F1 12 Tf #{text} ET", resources: "<< /Font << /F1 #{font} >> >>"))
  end

  # Shows text with the font program of a Prawn subset from the fixtures.
  def prawn_font_problems(text, entries: "", program: prawn_font_program)
    pdf = PdfBuilder.new
    file = pdf.stream("", program)
    descriptor = pdf.add("<< /Type /FontDescriptor /FontName /Test /Flags 4 /FontFile2 #{file} >>")
    font = pdf.add("<< /Type /Font /Subtype /TrueType /BaseFont /Test /FirstChar 32 /LastChar 33 " \
                   "/Widths [278 278] /FontDescriptor #{descriptor} #{entries} >>")
    problems(pdf.render_page(content: "BT /F1 12 Tf #{text} Tj ET", resources: "<< /Font << /F1 #{font} >> >>"))
  end

  def prawn_font_program
    objects = PDF::Reader::ObjectHash.new(PRAWN)
    font = objects.values.find { |object| object.is_a?(Hash) && object[:BaseFont] == :"a91b96+LiberationSans" }
    objects.deref_stream(objects.deref_hash(font[:FontDescriptor])[:FontFile2]).unfiltered_data
  end
end
