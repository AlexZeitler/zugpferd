require "test_helper"
require "zugpferd/pdf"

class EmbedErrorTest < Minitest::Test
  PDF = Zugpferd::PDF

  def test_inherits_from_the_library_error
    assert_operator PDF::EmbedError, :<, Zugpferd::Error
  end

  def test_is_the_parent_of_every_embedder_error
    [
      PDF::Embedder::GhostscriptNotFound,
      PDF::InMemoryEmbedder::GhostscriptNotFound,
      PDF::IncrementalEmbedder::NotPdfA,
      PDF::IncrementalEmbedder::Unsupported,
      PDF::IncrementalEmbedder::PdfReaderNotFound,
    ].each do |error|
      assert_operator error, :<, PDF::EmbedError, error.name
    end
  end

  def test_the_embedders_have_no_own_embed_error
    [PDF::Embedder, PDF::InMemoryEmbedder, PDF::IncrementalEmbedder].each do |embedder|
      assert_raises(NameError, embedder.name) { embedder::EmbedError }
    end
  end
end
