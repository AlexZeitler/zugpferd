require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalAnnotationFlagsTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental

  def test_accepts_the_print_flag
    assert_empty problems("/F 4")
    assert_empty problems("/F 132") # Print and Locked
  end

  def test_needs_an_f_entry
    assert_match(/page 1: Link annotation needs \/F with the Print flag/, problems("").first)
  end

  def test_needs_the_print_flag
    assert_equal 1, problems("/F 0").size
  end

  def test_rejects_hidden_invisible_and_no_view
    [1, 2, 32, 256].each { |flag| assert_equal 1, problems("/F #{4 | flag}").size, "flag #{flag}" }
  end

  def test_exempts_popups
    assert_empty problems("", subtype: "Popup")
  end

  private

  def problems(flags, subtype: "Link")
    pdf = PdfBuilder.new
    annotation = pdf.add("<< /Type /Annot /Subtype /#{subtype} /Rect [0 0 10 10] #{flags} >>")
    Incremental::AnnotationFlags.new(Incremental::Source.new(pdf.render_page(page: "/Annots [#{annotation}]"))).problems
  end
end
