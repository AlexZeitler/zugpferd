require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalVouchedContentTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental

  def test_accepts_an_embedded_font
    pdf = PdfBuilder.new
    font = embedded_font(pdf)

    assert_empty problems(pdf.render_page(resources: "<< /Font << /F1 #{font} >> >>"))
  end

  def test_finds_a_font_that_is_not_embedded
    pdf = PdfBuilder.new
    font = pdf.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")

    assert_match(/font Helvetica is not embedded/, problems(pdf.render_page(resources: "<< /Font << /F1 #{font} >> >>")).first)
  end

  def test_finds_a_font_written_inline
    resources = "<< /Font << /F1 << /Type /Font /Subtype /TrueType /BaseFont /Arial >> >> >>"

    assert_match(/font Arial is not embedded/, problems(PdfBuilder.new.render_page(resources: resources)).first)
  end

  def test_checks_the_descendant_of_a_composite_font
    pdf = PdfBuilder.new
    descriptor = pdf.add("<< /Type /FontDescriptor /FontName /Arial /Flags 32 >>")
    descendant = pdf.add("<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial /FontDescriptor #{descriptor} >>")
    font = pdf.add("<< /Type /Font /Subtype /Type0 /BaseFont /Arial /DescendantFonts [#{descendant}] >>")

    assert_equal 1, problems(pdf.render_page(resources: "<< /Font << /F1 #{font} >> >>")).size
  end

  def test_accepts_a_type3_font
    resources = "<< /Font << /F1 << /Type /Font /Subtype /Type3 /FontMatrix [0.001 0 0 0.001 0 0] >> >> >>"

    assert_empty problems(PdfBuilder.new.render_page(resources: resources))
  end

  def test_finds_a_launch_action_in_an_inline_annotation
    page = "/Annots [<< /Type /Annot /Subtype /Link /Rect [0 0 10 10] /F 4 /A << /S /Launch /F (x.pdf) >> >>]"

    assert_match(/Launch action, which PDF\/A does not allow/, problems(PdfBuilder.new.render_page(page: page)).first)
  end

  def test_finds_javascript
    catalog = "/OpenAction << /Type /Action /S /JavaScript /JS (app.alert(1)) >>"

    assert_match(/JavaScript action/, problems(PdfBuilder.new.render_page(catalog: catalog)).first)
  end

  def test_accepts_a_uri_action
    page = "/Annots [<< /Type /Annot /Subtype /Link /Rect [0 0 10 10] /F 4 /A << /S /URI /URI (https://x) >> >>]"

    assert_empty problems(PdfBuilder.new.render_page(page: page))
  end

  def test_finds_image_interpolation
    pdf = PdfBuilder.new
    image = pdf.stream("/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB " \
                       "/BitsPerComponent 8 /Interpolate true", "\x00\x00\x00")

    assert_match(/image with \/Interpolate true/,
      problems(pdf.render_page(resources: "<< /XObject << /Im1 #{image} >> >>")).first)
  end

  private

  def problems(bytes)
    Incremental::VouchedContent.new(Incremental::Source.new(bytes)).problems
  end

  # The font program is not a real one: only its presence is checked.
  def embedded_font(pdf)
    file = pdf.stream("/Length1 4", "fake")
    descriptor = pdf.add("<< /Type /FontDescriptor /FontName /Test /Flags 32 /FontFile2 #{file} >>")
    pdf.add("<< /Type /Font /Subtype /TrueType /BaseFont /Test /FontDescriptor #{descriptor} >>")
  end
end
