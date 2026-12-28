require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"
require "open3"
require "stringio"
require "tmpdir"

# What both Ghostscript embedders write in place of what zugferd.ps writes:
# the XMP Version property and the file specification's /AFRelationship;
# and the ICC profile they hand it for the output intent.
module EmbeddedMetadataTests
  include SampleInvoice
  include RequiredTools

  VENDOR_ZUGFERD = File.expand_path("../../vendor/zugferd", __dir__)

  def setup
    require_tool File.exist?(File.join(VENDOR_ZUGFERD, "zugferd.ps")), "zugferd.ps not found (run bin/setup-schemas)"
    require_tool ghostscript_available?, "Ghostscript not available"
  end

  # zugferd.ps writes 1p2 for XRECHNUNG, which Mustangproject rejects.
  def test_writes_the_xmp_version_mustangproject_accepts
    {
      ["2p1", "XRECHNUNG"] => "1.0",
      ["2p0", "XRECHNUNG"] => "2p0",
      ["2p1", "EN 16931"] => "1.0",
      ["2p0", "EN 16931"] => "2p0",
    }.each do |(version, level), value|
      assert_equal value, xmp_version(embed_sample(version, level)), "#{version} #{level}"
    end
  end

  # Factur-X 1.07.2, 6.2.2: the XML of MINIMUM and BASIC WL carries less
  # than the visible invoice. zugferd.ps writes /Alternative for every profile.
  def test_writes_the_af_relationship_of_the_profile
    {
      ["2p1", "MINIMUM"] => :Data,
      ["2p1", "BASIC WL"] => :Data,
      ["2p0", "BASIC WL"] => :Data,
      ["2p1", "EN 16931"] => :Alternative,
      ["2p1", "XRECHNUNG"] => :Alternative,
      ["1p0", "BASIC"] => :Alternative,
    }.each do |(version, level), relationship|
      assert_equal relationship, af_relationship(embed_sample(version, level)), "#{version} #{level}"
    end
  end

  # The ICC's freely licensed profile, not Ghostscript's AGPL default_rgb.icc.
  def test_writes_the_icc_srgb_profile_into_the_output_intent
    objects = PDF::Reader::ObjectHash.new(StringIO.new(embed_sample("2p1", "EN 16931")))
    intents = objects.deref_array!(objects.deref_hash!(objects.trailer[:Root])[:OutputIntents])

    assert_equal 1, intents.size
    assert_equal File.binread(Zugpferd::PDF::BaseEmbedder::SRGB_PROFILE_PATH),
      intents.first[:DestOutputProfile].unfiltered_data
  end

  private

  def embed_sample(version, level)
    embed(base_pdf, Zugpferd::CII::Writer.new.write(build_sample_invoice), version, level)
  end

  # Ghostscript writes the property as an element, e.g. <fx:Version>1.0</fx:Version>
  def xmp_version(pdf)
    objects = PDF::Reader::ObjectHash.new(StringIO.new(pdf))
    catalog = objects.deref_hash(objects.trailer[:Root])
    objects.deref_stream(catalog[:Metadata]).unfiltered_data[/<\w+:Version>([^<]*)</, 1]
  end

  # Ghostscript writes /AF entries that point to an object holding another
  # reference, so deref! follows references until a direct object.
  def af_relationship(pdf)
    objects = PDF::Reader::ObjectHash.new(StringIO.new(pdf))
    catalog = objects.deref_hash!(objects.trailer[:Root])
    Array(catalog[:AF]).first[:AFRelationship]
  end

  def base_pdf
    @base_pdf ||= Dir.mktmpdir do |dir|
      ps_path = File.join(dir, "base.ps")
      pdf_path = File.join(dir, "base.pdf")
      File.write(ps_path, <<~PS)
        %!PS-Adobe-3.0
        /Helvetica findfont 12 scalefont setfont
        72 750 moveto (Test Invoice) show
        showpage
      PS
      system("gs", "-dBATCH", "-dNOPAUSE", "-sDEVICE=pdfwrite", "-o", pdf_path, ps_path, [:out, :err] => File::NULL)
      File.binread(pdf_path)
    end
  end

  def ghostscript_available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end
end

class EmbedderMetadataTest < Minitest::Test
  include EmbeddedMetadataTests

  private

  def embed(pdf, xml, version, level)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "input.pdf")
      output = File.join(dir, "output.pdf")
      File.binwrite(input, pdf)
      Zugpferd::PDF::Embedder.new.embed(pdf_path: input, xml: xml, output_path: output,
        version: version, conformance_level: level)
      File.binread(output)
    end
  end
end

class InMemoryEmbedderMetadataTest < Minitest::Test
  include EmbeddedMetadataTests

  private

  def embed(pdf, xml, version, level)
    Zugpferd::PDF::InMemoryEmbedder.new.embed(pdf: pdf, xml: xml, version: version, conformance_level: level)
  end
end
