require "test_helper"
require "zugpferd/pdf"
require "tempfile"

class EmbedderTest < Minitest::Test
  def setup
    @embedder = Zugpferd::PDF::Embedder.new
  end

  def test_raises_on_missing_input_pdf
    assert_raises(ArgumentError) do
      @embedder.embed(
        pdf_path: "/nonexistent/file.pdf",
        xml: "<xml/>",
        output_path: "/tmp/out.pdf"
      )
    end
  end

  # The profile is one of Profile::ALL; strings such as "2p1" and "EN 16931" are not taken
  def test_raises_on_a_profile_that_is_none
    Tempfile.create(["test", ".pdf"]) do |f|
      f.write("%PDF-1.4 minimal")
      f.flush

      ["EN 16931", nil].each do |profile|
        err = assert_raises(ArgumentError) do
          @embedder.embed(pdf_path: f.path, xml: "<xml/>", output_path: "/tmp/out.pdf", profile: profile)
        end
        assert_match(/profile must be one of/, err.message)
      end
      assert_raises(ArgumentError) do
        @embedder.embed(pdf_path: f.path, xml: "<xml/>", output_path: "/tmp/out.pdf", version: "2p1")
      end
    end
  end

  def test_raises_on_a_modification_date_that_is_no_time
    Tempfile.create(["test", ".pdf"]) do |f|
      [nil, Date.new(2024, 6, 15), "2024-06-15"].each do |xml_modified_at|
        err = assert_raises(ArgumentError) do
          @embedder.embed(pdf_path: f.path, xml: "<xml/>", output_path: "/tmp/out.pdf", xml_modified_at: xml_modified_at)
        end
        assert_match(/xml_modified_at must be a Time/, err.message)
      end
    end
  end

  def test_formats_a_time_as_pdf_date
    {
      Time.new(2024, 6, 15, 12, 30, 45, "+02:00") => "D:20240615123045+02'00'",
      Time.new(2024, 1, 5, 8, 7, 9, "-03:30") => "D:20240105080709-03'30'",
      Time.new(2024, 1, 1, 0, 0, 0, "-00:30") => "D:20240101000000-00'30'",
      Time.utc(2024, 12, 31, 23, 59, 59) => "D:20241231235959+00'00'"
    }.each do |time, pdf_date|
      assert_equal pdf_date, @embedder.send(:pdf_date, time)
    end
  end
end
