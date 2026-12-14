require "open3"
require_relative "required_tools"
require_relative "sample_invoice"

module InMemoryEmbeddingHelper
  include SampleInvoice
  include RequiredTools

  VENDOR_ZUGFERD = File.expand_path("../../vendor/zugferd", __dir__)
  FIXTURE_PDF = File.expand_path("../fixtures/pdf/ghostscript-2p1.pdf", __dir__)

  def setup
    super
    require_tool ghostscript_available?, "Ghostscript not available"
    require_tool File.exist?(File.join(VENDOR_ZUGFERD, "zugferd.ps")), "zugferd.ps not found (run bin/setup-schemas)"
  end

  def embedder
    @embedder ||= Zugpferd::PDF::InMemoryEmbedder.new
  end

  def xml
    @xml ||= Zugpferd::CII::Writer.new.write(build_sample_invoice)
  end

  def create_zugferd_pdf(dir)
    output_pdf = File.join(dir, "zugferd.pdf")
    File.binwrite(output_pdf, embedder.embed(pdf: File.binread(FIXTURE_PDF), xml: xml))
    output_pdf
  end

  def ghostscript_available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end
end
