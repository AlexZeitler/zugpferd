require "time"
require "tmpdir"

# Tests every embedder must pass on the same input. A test class includes
# this module and defines:
#
#   embed(pdf, xml, profile, xml_modified_at: Time.now) # => the output PDF as a String
#
# The input is producers/ghostscript-pdfa2.pdf, which declares PDF/A-2,
# so the incremental embedder accepts it and Ghostscript converts it.
module EmbedderContract
  INPUT = File.expand_path("../fixtures/pdf/producers/ghostscript-pdfa2.pdf", __dir__)

  Profile = Zugpferd::PDF::Profile
  UBL = Zugpferd::SyntaxBinding::UBL_2_1
  CII = Zugpferd::SyntaxBinding::CII_D16B

  # syntax, profile, file name, Version property, ConformanceLevel property
  CASES = [
    [CII, Profile::ZUGFERD_2_1_EN16931, "factur-x.xml", "1.0", "EN 16931"],
    [UBL, Profile::ZUGFERD_2_1_EN16931, "factur-x.xml", "1.0", "EN 16931"],
    [CII, Profile::ZUGFERD_2_1_XRECHNUNG, "xrechnung.xml", "1.0", "XRECHNUNG"],
    [CII, Profile::ZUGFERD_2_1_BASIC_WL, "factur-x.xml", "1.0", "BASIC WL"],
    [CII, Profile::ZUGFERD_2_0_EN16931, "zugferd-invoice.xml", "2p0", "EN 16931"],
    [CII, Profile::ZUGFERD_2_0_XRECHNUNG, "xrechnung.xml", "2p0", "XRECHNUNG"],
    [CII, Profile::ZUGFERD_1_0_BASIC, "ZUGFeRD-invoice.xml", "1.0", "BASIC"],
    [CII, Profile::ZUGFERD_RC_BASIC, "ZUGFeRD-invoice.xml", "RC", "BASIC"]
  ].freeze

  def self.xml(syntax)
    invoice = Object.new.extend(SampleInvoice).build_sample_invoice
    syntax.equal?(UBL) ? Zugpferd::UBL::Writer.new.write(invoice) : Zugpferd::CII::Writer.new.write(invoice)
  end

  def test_contract_embeds_every_version_and_level
    CASES.each do |syntax, profile, file_name, version_value, xmp_level|
      xml = EmbedderContract.xml(syntax)
      invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), xml, profile))
      label = "#{syntax} #{profile.version} #{profile.conformance_level}"

      assert_equal file_name, invoice.file_name, label
      assert_equal xml.b, invoice.xml, label
      assert_equal version_value, invoice.xmp[:values]["Version"], label
      assert_equal xmp_level, invoice.xmp[:values]["ConformanceLevel"], label
      assert_equal file_name, invoice.xmp[:values]["DocumentFileName"], label
    end
  end

  def test_contract_writes_the_file_specification
    xml = EmbedderContract.xml(CII)
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), xml, Profile::ZUGFERD_2_1_EN16931))

    assert_equal :Alternative, invoice.af_relationship
    assert_equal :"text/xml", invoice.subtype
    assert_equal "ZUGFeRD electronic invoice", invoice.description
    assert_equal xml.bytesize, invoice.size
  end

  # Factur-X 6.2: the embedded file carries the date the XML was last
  # modified, written as PDF writes dates (ISO 32000-1, 7.9.4).
  def test_contract_writes_the_given_modification_date
    {
      Time.new(2024, 6, 15, 12, 30, 45, "+02:00") => "D:20240615123045+02'00'",
      Time.new(2024, 1, 5, 8, 7, 9, "-03:30") => "D:20240105080709-03'30'",
      Time.new(2024, 1, 1, 0, 0, 0, "-00:30") => "D:20240101000000-00'30'",
      Time.utc(2024, 12, 31, 23, 59, 59) => "D:20241231235959+00'00'"
    }.each do |xml_modified_at, mod_date|
      pdf = embed(File.binread(INPUT), EmbedderContract.xml(CII), Profile::ZUGFERD_2_1_EN16931, xml_modified_at: xml_modified_at)

      assert_equal mod_date, EmbeddedInvoice.new(pdf).mod_date
    end
  end

  def test_contract_writes_the_time_of_embedding_by_default
    before = Time.now.floor
    mod_date = EmbeddedInvoice.new(embed(File.binread(INPUT), EmbedderContract.xml(CII), Profile::ZUGFERD_2_1_EN16931)).mod_date
    after = Time.now

    assert_includes before..after, Time.strptime(mod_date.delete("'"), "D:%Y%m%d%H%M%S%z")
  end

  # Factur-X 1.07.2, 6.2.2: the XML of MINIMUM and BASIC WL carries less
  # than the visible invoice.
  def test_contract_relates_a_basic_wl_invoice_as_data
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), EmbedderContract.xml(CII), Profile::ZUGFERD_2_1_BASIC_WL))

    assert_equal :Data, invoice.af_relationship
  end

  def test_contract_identifies_the_output_as_pdfa_3b
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), EmbedderContract.xml(CII), Profile::ZUGFERD_2_1_EN16931))

    assert_equal "3", invoice.xmp[:pdfa_part]
    assert_equal "B", invoice.xmp[:pdfa_conformance]
    assert_equal "Factur-X PDFA Extension Schema", invoice.xmp[:schema]
    assert_equal "INVOICE", invoice.xmp[:values]["DocumentType"]
  end

  # Mustangproject validates the PDF/A-3 and the invoice.
  def test_contract_output_passes_mustang
    validator = Zugpferd::Validation::MustangValidator.new
    require_tool validator.available?, "Mustangproject not available (build with: docker compose build mustang)"

    with_output(Profile::ZUGFERD_2_1_XRECHNUNG) do |path|
      result = validator.validate(path)
      assert result.valid, "Mustangproject validation failed:\n#{result.output}"
    end
  end

  private

  def with_output(profile)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "zugferd.pdf")
      File.binwrite(path, embed(File.binread(INPUT), EmbedderContract.xml(CII), profile))
      yield path
    end
  end
end
