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

  def setup
    require_tool ZugferdPs.available?, "zugferd.ps not found (run bin/setup-schemas)"
    require_tool ghostscript_available?, "Ghostscript not available"
  end

  # zugferd.ps writes 1p2 for XRECHNUNG, which Mustangproject rejects.
  def test_writes_the_xmp_version_mustangproject_accepts
    {
      Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG => "1.0",
      Zugpferd::PDF::Profile::ZUGFERD_2_0_XRECHNUNG => "2p0",
      Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931 => "1.0",
      Zugpferd::PDF::Profile::ZUGFERD_2_0_EN16931 => "2p0"
    }.each do |profile, value|
      assert_equal value, xmp_version(embed_sample(profile)), profile.inspect
    end
  end

  # Factur-X 1.07.2, 6.2.2: the XML of MINIMUM and BASIC WL carries less
  # than the visible invoice. zugferd.ps writes /Alternative for every profile.
  def test_writes_the_af_relationship_of_the_profile
    {
      Zugpferd::PDF::Profile::ZUGFERD_2_1_MINIMUM => :Data,
      Zugpferd::PDF::Profile::ZUGFERD_2_1_BASIC_WL => :Data,
      Zugpferd::PDF::Profile::ZUGFERD_2_0_BASIC_WL => :Data,
      Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931 => :Alternative,
      Zugpferd::PDF::Profile::ZUGFERD_2_1_XRECHNUNG => :Alternative,
      Zugpferd::PDF::Profile::ZUGFERD_1_0_BASIC => :Alternative
    }.each do |profile, relationship|
      assert_equal relationship, af_relationship(embed_sample(profile)), profile.inspect
    end
  end

  # The ICC's freely licensed profile, not Ghostscript's AGPL default_rgb.icc.
  def test_writes_the_icc_srgb_profile_into_the_output_intent
    objects = PDF::Reader::ObjectHash.new(StringIO.new(embed_sample(Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931)))
    intents = objects.deref_array!(objects.deref_hash!(objects.trailer[:Root])[:OutputIntents])

    assert_equal 1, intents.size
    assert_equal File.binread(Zugpferd::PDF::BaseEmbedder::SRGB_PROFILE_PATH),
      intents.first[:DestOutputProfile].unfiltered_data
  end

  private

  def embed_sample(profile)
    embed(base_pdf, Zugpferd::CII::Writer.new.write(build_sample_invoice), profile)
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

  def embed(pdf, xml, profile)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "input.pdf")
      output = File.join(dir, "output.pdf")
      File.binwrite(input, pdf)
      Zugpferd::PDF::Embedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(pdf_path: input, xml: xml, output_path: output,
        profile: profile)
      File.binread(output)
    end
  end
end

class InMemoryEmbedderMetadataTest < Minitest::Test
  include EmbeddedMetadataTests

  private

  def embed(pdf, xml, profile)
    Zugpferd::PDF::InMemoryEmbedder.new(zugferd_ps_path: ZugferdPs::PATH).embed(pdf: pdf, xml: xml, profile: profile)
  end
end
