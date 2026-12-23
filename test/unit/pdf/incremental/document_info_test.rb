require "test_helper"
require "zugpferd/pdf"

class IncrementalDocumentInfoTest < Minitest::Test
  DocumentInfo = Zugpferd::PDF::Incremental::DocumentInfo

  def test_decodes_utf16_with_a_byte_order_mark
    assert_equal "Müller", DocumentInfo.text("\xFE\xFF\x00M\x00\xFC\x00l\x00l\x00e\x00r".b)
  end

  def test_decodes_utf8_with_a_byte_order_mark
    assert_equal "Müller", DocumentInfo.text("\xEF\xBB\xBFM\xC3\xBCller".b)
  end

  def test_decodes_pdf_doc_encoding_where_it_differs_from_latin1
    # 0x85 is an en dash and 0xA0 the euro sign in PDFDocEncoding
    assert_equal "Sum – 10 €, Müller", DocumentInfo.text("Sum \x85 10 \xA0, M\xFCller".b)
  end

  def test_returns_nil_for_anything_but_a_string
    assert_nil DocumentInfo.text(nil)
    assert_nil DocumentInfo.text(:Name)
  end

  def test_converts_pdf_dates_to_xmp_dates
    assert_equal "2024-12-31T12:30:15+01:00", DocumentInfo.xmp_date("D:20241231123015+01'00'")
    assert_equal "2024-12-31T12:30:15-05:30", DocumentInfo.xmp_date("D:20241231123015-05'30")
    assert_equal "2024-12-31T12:30:15Z", DocumentInfo.xmp_date("D:20241231123015Z")
    assert_equal "2024-01-01T00:00:00", DocumentInfo.xmp_date("D:2024")
    assert_nil DocumentInfo.xmp_date("yesterday")
  end

  def test_accepts_the_utc_forms_producers_write
    assert_equal "2024-12-31T12:30:15Z", DocumentInfo.xmp_date("D:20241231123015Z00'00'")
    assert_equal "2024-12-31T12:30:15+00:00", DocumentInfo.xmp_date("D:20241231123015+00'00'")
  end

  def test_rejects_text_after_the_date
    assert_nil DocumentInfo.xmp_date("D:2024garbage")
    assert_nil DocumentInfo.xmp_date("D:20241231123015+01'00' ")
  end

  def test_rejects_a_date_that_does_not_exist
    assert_nil DocumentInfo.xmp_date("D:20241399")
    assert_nil DocumentInfo.xmp_date("D:20230229")
    assert_nil DocumentInfo.xmp_date("D:20241231246000")
    assert_nil DocumentInfo.xmp_date("D:20241231120000+25'00'")
  end

  def test_reads_an_info_dictionary
    info = DocumentInfo.from_dictionary(Title: "Rechnung".b, Producer: "Skia/PDF m156".b,
      CreationDate: "D:20241231120000Z".b, Trapped: :False)

    assert_equal "Rechnung", info.title
    assert_equal "Skia/PDF m156", info.producer
    assert_equal "2024-12-31T12:00:00Z", info.creation_date
    assert_nil info.author
  end
end
