require "test_helper"
require "zugpferd/pdf"
require "zugpferd/validation/pdf_validator"
require "zugpferd/validation/mustang_validator"
require "tmpdir"
require "pathname"
require "minitest/mock"

class PdfInMemoryEmbeddingTest < Minitest::Test
  include InMemoryEmbeddingHelper

  def test_embed_with_invalid_pdf_input
    assert_raises(ArgumentError) { embedder.embed(pdf: 42, xml: xml) }
    assert_raises(ArgumentError) { embedder.embed(pdf: "", xml: xml) }
  end

  def test_embed_with_invalid_version
    assert_raises(ArgumentError) { embedder.embed(pdf: "%PDF-", xml: xml, version: "9p9") }
  end

  def test_embed_without_ghostscript
    Dir.mktmpdir do |empty_dir|
      with_path(empty_dir) do
        assert_raises(Zugpferd::PDF::InMemoryEmbedder::GhostscriptNotFound) do
          embedder.embed(pdf: "%PDF-", xml: xml)
        end
      end
    end
  end

  def test_embed_with_a_zugferd_ps_path_that_does_not_exist
    embedder = Zugpferd::PDF::InMemoryEmbedder.new(zugferd_ps_path: "/nonexistent/zugferd.ps")

    error = assert_raises(Zugpferd::PDF::EmbedError) { embedder.embed(pdf: "%PDF-", xml: xml) }
    assert_equal "zugferd.ps not found at /nonexistent/zugferd.ps", error.message
  end

  # GS_LIB adds to Ghostscript's search path, so its own zugferd.ps is found
  # the same way as the one Homebrew's Ghostscript installs.
  def test_uses_the_zugferd_ps_ghostscript_finds
    ZugferdPs.forget_lookup!
    with_gs_lib(File.dirname(ZugferdPs::PATH)) do
      embedder = Zugpferd::PDF::InMemoryEmbedder.new

      assert_equal ZugferdPs::PATH, File.realpath(embedder.send(:zugferd_ps_path))
      assert embedder.embed(pdf: File.binread(FIXTURE_PDF), xml: xml).start_with?("%PDF-")
    end
  ensure
    ZugferdPs.forget_lookup!
  end

  def test_takes_the_zugferd_ps_path_of_the_configuration
    Zugpferd.configure { |config| config.zugferd_ps_path = Pathname(ZugferdPs::PATH) }

    embedder = Zugpferd::PDF::InMemoryEmbedder.new
    assert_equal ZugferdPs::PATH, embedder.send(:zugferd_ps_path)
    assert embedder.embed(pdf: File.binread(FIXTURE_PDF), xml: xml).start_with?("%PDF-")
  ensure
    Zugpferd.reset_configuration!
  end

  def test_a_keyword_wins_over_the_configuration
    Zugpferd.configure { |config| config.zugferd_ps_path = "/configured/zugferd.ps" }

    embedder = Zugpferd::PDF::InMemoryEmbedder.new(zugferd_ps_path: ZugferdPs::PATH)
    assert_equal ZugferdPs::PATH, embedder.send(:zugferd_ps_path)
  ensure
    Zugpferd.reset_configuration!
  end

  # As on Debian and Ubuntu, whose Ghostscript has none.
  def test_names_the_ways_out_when_no_zugferd_ps_is_found
    Zugpferd::PDF::BaseEmbedder.stub(:found_zugferd_ps, nil) do
      error = assert_raises(Zugpferd::PDF::EmbedError) do
        Zugpferd::PDF::InMemoryEmbedder.new.embed(pdf: "%PDF-", xml: xml)
      end
      assert_includes error.message, "Set zugferd_ps_path:"
      assert_includes error.message, "IncrementalEmbedder"
    end
  end

  def test_embed_when_pdf_building_fails
    error = assert_raises(Zugpferd::PDF::EmbedError) do
      embedder.embed(pdf: "not a pdf", xml: xml)
    end
    assert_match(/Ghostscript failed/, error.message)
  end

  def test_embed_when_pdf_building_succeeds
    Dir.mktmpdir do |dir|
      output_pdf = create_zugferd_pdf(dir)

      assert_equal "%PDF-", File.binread(output_pdf, 5), "Output must be a PDF file"
      assert_equal xml.b, Zugpferd::PDF::Extractor.new.extract(pdf_path: output_pdf).xml
    end
  end

  private

  def with_path(path)
    previous = ENV["PATH"]
    ENV["PATH"] = path
    yield
  ensure
    ENV["PATH"] = previous
  end

  def with_gs_lib(dir)
    previous = ENV["GS_LIB"]
    ENV["GS_LIB"] = dir
    yield
  ensure
    ENV["GS_LIB"] = previous
  end
end

class PdfInMemoryVeraPdfValidationTest < Minitest::Test
  include InMemoryEmbeddingHelper

  def setup
    super
    @pdf_validator = Zugpferd::Validation::PdfValidator.new(port: 8081)
    require_tool @pdf_validator.available?, "veraPDF not available (start with: docker compose up -d verapdf)"
  end

  def test_in_memory_embedded_pdf_is_pdfa3b_compliant
    Dir.mktmpdir do |dir|
      result = @pdf_validator.validate(create_zugferd_pdf(dir), profile: "3b")

      assert result.compliant,
        "PDF/A-3b validation failed:\n" +
          result.failures.map { |f| "  #{f[:description]}" }.join("\n")
    end
  end
end

class PdfInMemoryMustangValidationTest < Minitest::Test
  include InMemoryEmbeddingHelper

  def setup
    super
    @mustang_validator = Zugpferd::Validation::MustangValidator.new
    require_tool @mustang_validator.available?, "Mustangproject not available (build with: docker compose build mustang)"
  end

  def test_in_memory_embedded_pdf_passes_mustang_validation
    Dir.mktmpdir do |dir|
      result = @mustang_validator.validate(create_zugferd_pdf(dir))

      assert result.valid,
        "Mustangproject validation failed:\n#{result.output}"
    end
  end
end
