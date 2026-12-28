require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalAnnotationAppearancesTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental

  def test_accepts_an_appearance_stream
    pdf = PdfBuilder.new
    appearance = pdf.stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10]", "")

    assert_empty problems(pdf, "/Subtype /Text /AP << /N #{appearance} >>")
  end

  # Prawn's text_annotation writes none.
  def test_finds_an_annotation_without_one
    assert_equal ["page 1: Text annotation has no appearance stream (/AP) (in Prawn: text_annotation writes " \
                  "none) (ISO 19005-3, 6.3.3)"], problems(PdfBuilder.new, "/Subtype /Text")
  end

  def test_exempts_links_and_popups
    assert_empty problems(PdfBuilder.new, "/Subtype /Link")
    assert_empty problems(PdfBuilder.new, "/Subtype /Popup")
  end

  def test_exempts_an_annotation_without_width_and_height
    assert_empty problems(PdfBuilder.new, "/Subtype /Text", rect: "[5 5 5 5]")
  end

  def test_needs_one_for_an_annotation_with_only_a_width
    assert_equal 1, problems(PdfBuilder.new, "/Subtype /Text", rect: "[0 5 10 5]").size
  end

  private

  def problems(pdf, entries, rect: "[0 0 10 10]")
    annotation = pdf.add("<< /Type /Annot #{entries} /Rect #{rect} /F 4 >>")
    source = Incremental::Source.new(pdf.render_page(page: "/Annots [#{annotation}]"))
    Incremental::AnnotationAppearances.new(source).problems
  end
end
