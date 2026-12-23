require "tmpdir"

# Tests both embedders must pass on the same input. A test class includes
# this module and defines:
#
#   embed(pdf, xml, version, level) # => the output PDF as a String
#
# The input is producers/ghostscript-pdfa2.pdf, which declares PDF/A-2,
# so the incremental embedder accepts it and Ghostscript converts it.
module EmbedderContract
  INPUT = File.expand_path("../fixtures/pdf/producers/ghostscript-pdfa2.pdf", __dir__)

  # syntax, version, conformance level, file name, Version property,
  # ConformanceLevel property (rc writes BASIC for a level it does not have)
  CASES = [
    [:cii, "2p1", "EN 16931", "factur-x.xml", "1.0", "EN 16931"],
    [:ubl, "2p1", "EN 16931", "factur-x.xml", "1.0", "EN 16931"],
    [:cii, "2p1", "XRECHNUNG", "xrechnung.xml", "1.0", "XRECHNUNG"],
    [:cii, "2p1", "BASIC WL", "factur-x.xml", "1.0", "BASIC WL"],
    [:cii, "2p0", "EN 16931", "zugferd-invoice.xml", "2p0", "EN 16931"],
    [:cii, "2p0", "XRECHNUNG", "xrechnung.xml", "2p0", "XRECHNUNG"],
    [:cii, "1p0", "BASIC", "ZUGFeRD-invoice.xml", "1.0", "BASIC"],
    [:cii, "rc", "EN 16931", "ZUGFeRD-invoice.xml", "RC", "BASIC"],
  ].freeze

  def self.xml(syntax)
    invoice = Object.new.extend(SampleInvoice).build_sample_invoice
    syntax == :ubl ? Zugpferd::UBL::Writer.new.write(invoice) : Zugpferd::CII::Writer.new.write(invoice)
  end

  def test_contract_embeds_every_version_and_level
    CASES.each do |syntax, version, level, file_name, version_value, xmp_level|
      xml = EmbedderContract.xml(syntax)
      invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), xml, version, level))
      label = "#{syntax} #{version} #{level}"

      assert_equal file_name, invoice.file_name, label
      assert_equal xml.b, invoice.xml, label
      assert_equal version_value, invoice.xmp[:values]["Version"], label
      assert_equal xmp_level, invoice.xmp[:values]["ConformanceLevel"], label
      assert_equal file_name, invoice.xmp[:values]["DocumentFileName"], label
    end
  end

  def test_contract_writes_the_file_specification
    xml = EmbedderContract.xml(:cii)
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), xml, "2p1", "EN 16931"))

    assert_equal :Alternative, invoice.af_relationship
    assert_equal :"text/xml", invoice.subtype
    assert_equal "ZUGFeRD electronic invoice", invoice.description
    assert_equal xml.bytesize, invoice.size
  end

  # Factur-X 1.07.2, 6.2.2: the XML of MINIMUM and BASIC WL carries less
  # than the visible invoice.
  def test_contract_relates_a_basic_wl_invoice_as_data
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), EmbedderContract.xml(:cii), "2p1", "BASIC WL"))

    assert_equal :Data, invoice.af_relationship
  end

  def test_contract_identifies_the_output_as_pdfa_3b
    invoice = EmbeddedInvoice.new(embed(File.binread(INPUT), EmbedderContract.xml(:cii), "2p1", "EN 16931"))

    assert_equal "3", invoice.xmp[:pdfa_part]
    assert_equal "B", invoice.xmp[:pdfa_conformance]
    assert_equal "Factur-X PDFA Extension Schema", invoice.xmp[:schema]
    assert_equal "INVOICE", invoice.xmp[:values]["DocumentType"]
  end

  # Mustangproject validates the PDF/A-3 and the invoice.
  def test_contract_output_passes_mustang
    validator = Zugpferd::Validation::MustangValidator.new
    require_tool validator.available?, "Mustangproject not available (build with: docker compose build mustang)"

    with_output("XRECHNUNG") do |path|
      result = validator.validate(path)
      assert result.valid, "Mustangproject validation failed:\n#{result.output}"
    end
  end

  private

  def with_output(level)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "zugferd.pdf")
      File.binwrite(path, embed(File.binread(INPUT), EmbedderContract.xml(:cii), "2p1", level))
      yield path
    end
  end
end
