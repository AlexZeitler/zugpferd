require "test_helper"
require "zugpferd/pdf"
require "tmpdir"

# Decision 5 of #116: to_pdf embeds the CII into the visual PDF of the
# application with the profile of the target, so that XML and PDF cannot
# state different things.
class OutgoingToPdfTest < Minitest::Test
  include InMemoryEmbeddingHelper
  include OutgoingSample

  def test_embeds_the_xml_with_the_profile_of_the_target
    {
      Zugpferd::Builder::Target::XRECHNUNG_3_0_CII => "XRECHNUNG",
      Zugpferd::Builder::Target::ZUGFERD_BASIC => "BASIC",
      Zugpferd::Builder::Target::ZUGFERD_EN16931 => "EN 16931"
    }.each do |target, level|
      document = outgoing_document(target: target) do |invoice|
        invoice.line(**sample_line("1", "10.00"), vat_category: VatCategory.standard(19))
      end

      pdf = document.to_pdf(File.binread(FIXTURE_PDF), embedder: embedder)

      Dir.mktmpdir do |dir|
        path = File.join(dir, "invoice.pdf")
        File.binwrite(path, pdf)
        result = Zugpferd::PDF::Extractor.new.extract(pdf_path: path)

        assert_equal document.to_xml.b, result.xml, target.to_s
        assert_equal Zugpferd::SyntaxBinding::CII_D16B, result.syntax, target.to_s
      end
      assert_includes pdf.b, "<fx:ConformanceLevel>#{level}</fx:ConformanceLevel>".b, target.to_s
    end
  end
end
