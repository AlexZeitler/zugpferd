require "test_helper"
require "zugpferd/pdf"
require "zugpferd/validation/mustang_validator"
require "tmpdir"

# The same tests for every embedder, from test/support/embedder_contract.rb,
# and a direct comparison of their results.

class GhostscriptEmbedderContractTest < Minitest::Test
  include SampleInvoice
  include RequiredTools
  include EmbedderContract

  def setup
    require_tool File.exist?(File.expand_path("../../vendor/zugferd/zugferd.ps", __dir__)),
      "zugferd.ps not found (run bin/setup-schemas)"
    require_tool GhostscriptCheck.available?, "Ghostscript not available"
  end

  private

  def embed(pdf, xml, version, level, xml_modified_at: Time.now)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "input.pdf")
      output = File.join(dir, "output.pdf")
      File.binwrite(input, pdf)
      Zugpferd::PDF::Embedder.new.embed(pdf_path: input, xml: xml, output_path: output,
        version: version, conformance_level: level, xml_modified_at: xml_modified_at)
      File.binread(output)
    end
  end
end

class InMemoryEmbedderContractTest < Minitest::Test
  include SampleInvoice
  include RequiredTools
  include EmbedderContract

  def setup
    require_tool File.exist?(File.expand_path("../../vendor/zugferd/zugferd.ps", __dir__)),
      "zugferd.ps not found (run bin/setup-schemas)"
    require_tool GhostscriptCheck.available?, "Ghostscript not available"
  end

  private

  def embed(pdf, xml, version, level, xml_modified_at: Time.now)
    Zugpferd::PDF::InMemoryEmbedder.new.embed(pdf: pdf, xml: xml, version: version, conformance_level: level,
      xml_modified_at: xml_modified_at)
  end
end

class IncrementalEmbedderContractTest < Minitest::Test
  include SampleInvoice
  include RequiredTools
  include EmbedderContract

  private

  def embed(pdf, xml, version, level, xml_modified_at: Time.now)
    Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: pdf, xml: xml, version: version, conformance_level: level,
      xml_modified_at: xml_modified_at)
  end
end

# Embeds the same input with both and compares what a reader sees: the
# attachment, its file specification and the XMP values. The bytes differ,
# since Ghostscript rewrites the PDF and the incremental embedder appends.
# Both get the same modification date, which a reader sees as well.
class EmbedderParityTest < Minitest::Test
  include SampleInvoice
  include RequiredTools

  def setup
    require_tool File.exist?(File.expand_path("../../vendor/zugferd/zugferd.ps", __dir__)),
      "zugferd.ps not found (run bin/setup-schemas)"
    require_tool GhostscriptCheck.available?, "Ghostscript not available"
  end

  # A PDF/A export the producer declares, and a Chrome PDF the caller
  # vouches for, as Ferrum renders it.
  MODIFIED_AT = Time.new(2024, 6, 15, 12, 30, 45, "+02:00")

  INPUTS = {
    "pdfa" => [EmbedderContract::INPUT, false],
    "chrome" => [File.expand_path("../fixtures/pdf/producers/chrome.pdf", __dir__), true],
  }.freeze

  INPUTS.each do |input_name, (input_path, declare_pdfa)|
    EmbedderContract::CASES.each do |syntax, version, level, _file_name, _version_value, _xmp_level|
      define_method("test_same_result_for_#{input_name}_#{syntax}_#{version}_#{level.downcase.tr(" ", "_")}") do
        xml = EmbedderContract.xml(syntax)
        pdf = File.binread(input_path)

        ghostscript = EmbeddedInvoice.new(ghostscript(pdf, xml, version, level))
        incremental = EmbeddedInvoice.new(Zugpferd::PDF::IncrementalEmbedder.new.embed(
          pdf: pdf, xml: xml, version: version, conformance_level: level, declare_pdfa: declare_pdfa,
          xml_modified_at: MODIFIED_AT
        ))

        assert_equal ghostscript.to_h, incremental.to_h
      end
    end
  end

  private

  def ghostscript(pdf, xml, version, level)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "input.pdf")
      output = File.join(dir, "output.pdf")
      File.binwrite(input, pdf)
      Zugpferd::PDF::Embedder.new.embed(pdf_path: input, xml: xml, output_path: output,
        version: version, conformance_level: level, xml_modified_at: MODIFIED_AT)
      File.binread(output)
    end
  end
end
