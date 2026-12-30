require "test_helper"
require "zugpferd/pdf"
require "zugpferd/validation/pdf_validator"
require "zugpferd/validation/mustang_validator"
require "tmpdir"
require "time"
require "pdf-reader"

class PdfEmbeddingTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include RequiredTools

  def setup
    require_tool ZugferdPs.available?, "zugferd.ps not found (run bin/setup-schemas)"
    require_tool ghostscript_available?, "Ghostscript not available"
    require_tool testsuite_available?, "Testsuite not available"
  end

  def test_embed_cii_into_pdf
    Dir.mktmpdir do |dir|
      output_pdf = File.join(dir, "zugferd.pdf")
      base_pdf = create_base_pdf(dir)

      invoice = build_sample_invoice
      xml = Zugpferd::CII::Writer.new.write(invoice)

      embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH)
      result = embedder.embed(
        pdf_path: base_pdf,
        xml: xml,
        output_path: output_pdf,
        profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931
      )

      assert_equal output_pdf, result
      assert File.exist?(output_pdf), "Output PDF must exist"
      assert File.size(output_pdf) > 0, "Output PDF must not be empty"

      # Verify it's a valid PDF
      header = File.binread(output_pdf, 5)
      assert_equal "%PDF-", header, "Output must be a PDF file"
    end
  end

  def test_embed_ubl_into_pdf
    Dir.mktmpdir do |dir|
      output_pdf = File.join(dir, "zugferd_ubl.pdf")
      base_pdf = create_base_pdf(dir)

      invoice = build_sample_invoice
      xml = Zugpferd::UBL::Writer.new.write(invoice)

      embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH)
      embedder.embed(
        pdf_path: base_pdf,
        xml: xml,
        output_path: output_pdf,
        profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931
      )

      assert File.exist?(output_pdf), "Output PDF must exist"
      assert File.size(output_pdf) > 0, "Output PDF must not be empty"
    end
  end

  def test_embed_with_different_versions
    Dir.mktmpdir do |dir|
      base_pdf = create_base_pdf(dir)
      invoice = build_sample_invoice
      xml = Zugpferd::CII::Writer.new.write(invoice)
      embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH)

      [Zugpferd::PDF::Profile::ZUGFERD_1_0_BASIC, Zugpferd::PDF::Profile::ZUGFERD_2_0_EN16931,
        Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931].each do |profile|
        output_pdf = File.join(dir, "zugferd_#{profile.version}.pdf")

        embedder.embed(
          pdf_path: base_pdf,
          xml: xml,
          output_path: output_pdf,
          profile: profile
        )

        assert File.exist?(output_pdf), "PDF for version #{profile.version} must exist"
      end
    end
  end

  def test_extract_returns_the_embedded_xml_byte_for_byte
    Dir.mktmpdir do |dir|
      base_pdf = create_base_pdf(dir)
      cii = Zugpferd::CII::Writer.new.write(build_sample_invoice)
      ubl = Zugpferd::UBL::Writer.new.write(build_sample_invoice)

      [
        [cii, Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931, "factur-x.xml"],
        [ubl, Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931, "factur-x.xml"],
        [cii, Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG, "xrechnung.xml"],
        [cii, Zugpferd::PDF::Profile::ZUGFERD_2_0_EN16931, "zugferd-invoice.xml"],
        [cii, Zugpferd::PDF::Profile::ZUGFERD_1_0_BASIC, "ZUGFeRD-invoice.xml"],
        [cii, Zugpferd::PDF::Profile::ZUGFERD_RC_BASIC, "ZUGFeRD-invoice.xml"]
      ].each do |xml, profile, filename|
        output_pdf = File.join(dir, "roundtrip_#{profile.version}_#{profile.conformance_level.tr(" ", "_")}.pdf")
        Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(
          pdf_path: base_pdf, xml: xml, output_path: output_pdf,
          profile: profile
        )

        result = Zugpferd::PDF::Extractor.new.extract(pdf_path: output_pdf)

        assert_equal filename, result.filename, "file name for #{profile.inspect}"
        assert_equal xml.b, result.xml, "XML for #{profile.inspect}"
      end
    end
  end

  def test_writes_the_given_modification_date_of_the_xml
    {
      Time.new(2024, 6, 15, 12, 30, 45, "+02:00") => "D:20240615123045+02'00'",
      Time.new(2024, 1, 5, 8, 7, 9, "-03:30") => "D:20240105080709-03'30'",
      Time.utc(2024, 12, 31, 23, 59, 59) => "D:20241231235959+00'00'"
    }.each do |xml_modified_at, mod_date|
      assert_equal mod_date, embedded_file_mod_date(xml_modified_at: xml_modified_at)
    end
  end

  # zugferd.ps writes D:20130121081433+01'00' if it gets no date
  def test_writes_the_time_of_embedding_as_modification_date_by_default
    before = Time.now.floor
    mod_date = embedded_file_mod_date
    after = Time.now

    written = Time.strptime(mod_date.delete("'"), "D:%Y%m%d%H%M%S%z")
    assert_includes before..after, written
  end

  def test_embed_with_testsuite_fixture
    fixture = testsuite_cii_fixtures.first
    skip "No CII fixtures found" unless fixture

    xml = File.read(fixture)

    Dir.mktmpdir do |dir|
      base_pdf = create_base_pdf(dir)
      output_pdf = File.join(dir, "fixture_zugferd.pdf")

      embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH)
      embedder.embed(
        pdf_path: base_pdf,
        xml: xml,
        output_path: output_pdf,
        profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931
      )

      assert File.exist?(output_pdf)
      assert File.size(output_pdf) > 0
    end
  end

  private

  # The ModDate in the Params of the embedded file, as the PDF holds it
  def embedded_file_mod_date(**options)
    Dir.mktmpdir do |dir|
      output_pdf = File.join(dir, "mod_date.pdf")
      Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(
        pdf_path: create_base_pdf(dir), xml: Zugpferd::CII::Writer.new.write(build_sample_invoice),
        output_path: output_pdf, **options
      )

      objects = PDF::Reader.new(output_pdf).objects
      file = objects.values.find { |o| o.is_a?(PDF::Reader::Stream) && o.hash[:Type] == :EmbeddedFile }
      objects.deref(file.hash[:Params])[:ModDate]
    end
  end

  def ghostscript_available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end

  def create_base_pdf(dir)
    ps_path = File.join(dir, "base.ps")
    pdf_path = File.join(dir, "base.pdf")

    File.write(ps_path, <<~PS)
      %!PS-Adobe-3.0
      /Helvetica findfont 12 scalefont setfont
      72 750 moveto (Test Invoice) show
      showpage
    PS

    system("gs", "-dBATCH", "-dNOPAUSE", "-sDEVICE=pdfwrite",
      "-o", pdf_path, ps_path,
      [:out, :err] => File::NULL)

    pdf_path
  end
end

class PdfVeraPdfValidationTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include RequiredTools

  def setup
    require_tool ZugferdPs.available?, "zugferd.ps not found (run bin/setup-schemas)"
    require_tool ghostscript_available?, "Ghostscript not available"
    @pdf_validator = Zugpferd::Validation::PdfValidator.new(port: 8081)
    require_tool @pdf_validator.available?, "veraPDF not available (start with: docker compose up -d verapdf)"
  end

  def test_embedded_pdf_is_pdfa3b_compliant
    Dir.mktmpdir do |dir|
      output_pdf = create_zugferd_pdf(dir)

      result = @pdf_validator.validate(output_pdf, profile: "3b")

      assert result.compliant,
        "PDF/A-3b validation failed:\n" +
          result.failures.map { |f| "  #{f[:description]}" }.join("\n")
    end
  end

  private

  def ghostscript_available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end

  def create_zugferd_pdf(dir)
    ps_path = File.join(dir, "base.ps")
    base_pdf = File.join(dir, "base.pdf")
    output_pdf = File.join(dir, "zugferd.pdf")

    File.write(ps_path, <<~PS)
      %!PS-Adobe-3.0
      /Helvetica findfont 12 scalefont setfont
      72 750 moveto (Test Invoice) show
      showpage
    PS

    system("gs", "-dBATCH", "-dNOPAUSE", "-sDEVICE=pdfwrite",
      "-o", base_pdf, ps_path,
      [:out, :err] => File::NULL)

    invoice = build_sample_invoice
    xml = Zugpferd::CII::Writer.new.write(invoice)

    Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(
      pdf_path: base_pdf,
      xml: xml,
      output_path: output_pdf,
      profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG
    )

    output_pdf
  end
end

class PdfMustangValidationTest < Minitest::Test
  include ValidatorHelper
  include SampleInvoice
  include RequiredTools

  def setup
    require_tool ZugferdPs.available?, "zugferd.ps not found (run bin/setup-schemas)"
    require_tool ghostscript_available?, "Ghostscript not available"
    @mustang_validator = Zugpferd::Validation::MustangValidator.new
    require_tool @mustang_validator.available?, "Mustangproject not available (build with: docker compose build mustang)"
  end

  def test_embedded_pdf_passes_mustang_validation
    Dir.mktmpdir do |dir|
      output_pdf = create_zugferd_pdf(dir)

      result = @mustang_validator.validate(output_pdf)

      assert result.valid,
        "Mustangproject validation failed:\n#{result.output}"
    end
  end

  private

  def ghostscript_available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end

  def create_zugferd_pdf(dir)
    ps_path = File.join(dir, "base.ps")
    base_pdf = File.join(dir, "base.pdf")
    output_pdf = File.join(dir, "zugferd.pdf")

    File.write(ps_path, <<~PS)
      %!PS-Adobe-3.0
      /Helvetica findfont 12 scalefont setfont
      72 750 moveto (Test Invoice) show
      showpage
    PS

    system("gs", "-dBATCH", "-dNOPAUSE", "-sDEVICE=pdfwrite",
      "-o", base_pdf, ps_path,
      [:out, :err] => File::NULL)

    invoice = build_sample_invoice
    xml = Zugpferd::CII::Writer.new.write(invoice)

    Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(
      pdf_path: base_pdf,
      xml: xml,
      output_path: output_pdf,
      profile: Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG
    )

    output_pdf
  end
end
