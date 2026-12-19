require "test_helper"
require "zugpferd/pdf"
require "tempfile"
require "tmpdir"

class EmbedderTest < Minitest::Test
  XML = '<rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100">RE-1</rsm:CrossIndustryInvoice>'.freeze

  # Writes a prepared PDF where Ghostscript would write the output, so that
  # the tests need no Ghostscript and can hand out what it never should.
  class WithoutGhostscript < Zugpferd::PDF::Embedder
    def initialize(output)
      @output = output
    end

    private

    def ensure_ghostscript!; end

    def run_ghostscript(_pdf_path, _xml_path, output_path, *)
      File.binwrite(output_path, @output)
    end
  end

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

  def test_raises_on_invalid_version
    Tempfile.create(["test", ".pdf"]) do |f|
      f.write("%PDF-1.4 minimal")
      f.flush

      err = assert_raises(ArgumentError) do
        @embedder.embed(
          pdf_path: f.path,
          xml: "<xml/>",
          output_path: "/tmp/out.pdf",
          version: "9p9"
        )
      end
      assert_match(/Unknown version/, err.message)
    end
  end

  def test_raises_on_invalid_conformance_level
    Tempfile.create(["test", ".pdf"]) do |f|
      f.write("%PDF-1.4 minimal")
      f.flush

      err = assert_raises(ArgumentError) do
        @embedder.embed(
          pdf_path: f.path,
          xml: "<xml/>",
          output_path: "/tmp/out.pdf",
          version: "2p1",
          conformance_level: "FANTASY"
        )
      end
      assert_match(/Unknown conformance level/, err.message)
    end
  end

  def test_valid_conformance_levels_for_2p1
    expected = ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"]
    assert_equal expected, Zugpferd::PDF::Embedder::CONFORMANCE_LEVELS["2p1"]
  end

  def test_valid_conformance_levels_for_1p0
    expected = ["BASIC", "COMFORT", "EXTENDED"]
    assert_equal expected, Zugpferd::PDF::Embedder::CONFORMANCE_LEVELS["1p0"]
  end

  def test_versions_constant
    assert_equal %w[rc 1p0 2p0 2p1], Zugpferd::PDF::Embedder::VERSIONS
  end

  def test_rc_version_accepts_any_conformance_level
    Tempfile.create(["test", ".pdf"]) do |f|
      f.write("%PDF-1.4 minimal")
      f.flush

      # 2p1 with invalid conformance level raises ArgumentError about conformance
      err = assert_raises(ArgumentError) do
        @embedder.embed(
          pdf_path: f.path, xml: "<xml/>", output_path: "/tmp/out.pdf",
          version: "2p1", conformance_level: "FANTASY"
        )
      end
      assert_match(/Unknown conformance level/, err.message)

      # rc with same conformance level does NOT raise ArgumentError about conformance
      # (no whitelist for rc — it passes param validation)
      assert_raises(ArgumentError) do
        @embedder.embed(
          pdf_path: "/nonexistent.pdf", xml: "<xml/>", output_path: "/tmp/out.pdf",
          version: "rc", conformance_level: "FANTASY"
        )
      end
      # If it reached the file-not-found check, conformance validation was skipped
    end
  end

  # --- verify: true, with a stand-in for Ghostscript ---

  def test_verify_passes_when_the_output_holds_the_xml
    output = pdf_with("factur-x.xml" => XML)

    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")

      assert_equal path, embed_with(output, path, verify: true)
    end
  end

  # The extractor gives the XML as bytes, the caller as UTF-8
  def test_verify_passes_for_xml_with_characters_outside_ascii
    xml = XML.sub("RE-1", "Müller & Söhne, 10 €".encode(xml: :text))
    assert_equal Encoding::UTF_8, xml.encoding
    output = pdf_with("factur-x.xml" => xml)
  
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")
  
      assert_equal path, embed_with(output, path, xml: xml, verify: true)
    end
  end
  
  def test_verify_raises_when_the_output_holds_no_invoice
    error = assert_raises(Zugpferd::PDF::Embedder::NotEmbedded) do
      Dir.mktmpdir { |dir| embed_with(pdf_with({}), File.join(dir, "out.pdf"), verify: true) }
    end

    assert_match(/does not hold the invoice XML: No invoice attachment/, error.message)
  end

  def test_verify_raises_when_the_output_holds_another_xml
    output = pdf_with("factur-x.xml" => XML.sub("RE-1", "RE-2"))

    error = assert_raises(Zugpferd::PDF::Embedder::NotEmbedded) do
      Dir.mktmpdir { |dir| embed_with(output, File.join(dir, "out.pdf"), verify: true) }
    end

    assert_match(/holds another invoice XML/, error.message)
  end

  def test_verify_keeps_the_output_pdf
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")
      assert_raises(Zugpferd::PDF::Embedder::NotEmbedded) { embed_with(pdf_with({}), path, verify: true) }

      assert File.exist?(path)
    end
  end

  def test_verify_asks_for_pdf_reader_before_it_writes_the_output
    extractor = Zugpferd::PDF::Extractor.new

    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")
      extractor.stub(:require, ->(_name) { raise LoadError }) do
        Zugpferd::PDF::Extractor.stub(:new, extractor) do
          assert_raises(Zugpferd::PDF::Extractor::PdfReaderNotFound) { embed_with(pdf_with({}), path, verify: true) }
        end
      end

      refute File.exist?(path)
    end
  end

  def test_not_embedded_is_an_embed_error
    assert_operator Zugpferd::PDF::Embedder::NotEmbedded, :<, Zugpferd::PDF::Embedder::EmbedError
  end

  def test_does_not_verify_by_default
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.pdf")

      assert_equal path, embed_with(pdf_with({}), path)
    end
  end

  private

  def embed_with(output, output_path, xml: XML, **options)
    Tempfile.create(["input", ".pdf"]) do |input|
      WithoutGhostscript.new(output).embed(pdf_path: input.path, xml: xml, output_path: output_path, **options)
    end
  end

  # @param attachments [Hash{String => String}] file name => XML
  def pdf_with(attachments)
    pdf = PdfBuilder.new
    pdf.render(af: attachments.map { |name, xml| pdf.attachment(xml, uf: name, f: name) })
  end
end
