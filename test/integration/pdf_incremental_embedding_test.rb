require "test_helper"
require "zugpferd/pdf"
require "zugpferd/validation/mustang_validator"
require "zugpferd/validation/pdf_validator"
require "tmpdir"

# The incremental embedder's output for every producer fixture it accepts
# must pass veraPDF as PDF/A-3b and Mustangproject, which checks the invoice
# and its metadata. The embedder trusts the PDF/A declaration, the
# producer's or the caller's, so this is where a producer whose output does
# not meet PDF/A would show.
class PdfIncrementalEmbeddingTest < Minitest::Test
  include RequiredTools

  PRODUCERS = File.expand_path("../fixtures/pdf/producers", __dir__)
  XML = File.binread(File.expand_path("../fixtures/cii/invoice.xml", __dir__))
  # fixture => whether the caller has to vouch for it (declare_pdfa)
  ACCEPTED = {
    "libreoffice-pdfa3.pdf" => false,
    "qpdf-object-streams.pdf" => false,
    "ghostscript-pdfa2.pdf" => false,
    "chrome.pdf" => true,
    "prawn.pdf" => true,
  }.freeze

  def setup
    @pdf_validator = Zugpferd::Validation::PdfValidator.new(port: 8081)
    require_tool @pdf_validator.available?, "veraPDF not available (start with: docker compose up -d verapdf)"
    @validator = Zugpferd::Validation::MustangValidator.new
    require_tool @validator.available?, "Mustangproject not available (build with: docker compose build mustang)"
  end

  ACCEPTED.each do |fixture, declare_pdfa|
    define_method("test_#{fixture.delete_suffix(".pdf").tr("-", "_")}_passes_verapdf_and_mustang") do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "zugferd.pdf")
        input = File.binread(File.join(PRODUCERS, fixture))
        File.binwrite(path, Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: input, xml: XML, declare_pdfa: declare_pdfa))

        pdfa = @pdf_validator.validate(path, profile: "3b")
        assert pdfa.compliant, "#{fixture}: PDF/A-3b validation failed:\n" +
          pdfa.failures.map { |failure| "  #{failure[:clause]}: #{failure[:description]}" }.join("\n")

        result = @validator.validate(path)
        assert result.valid, "#{fixture}: Mustangproject validation failed:\n#{result.output}"
      end
    end
  end
end
