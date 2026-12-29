# Ghostscript's zugferd.ps as bin/setup-schemas downloads it. It is not
# part of the gem, so the tests pass it to the embedders as zugferd_ps_path:.
module ZugferdPs
  PATH = File.expand_path("../../vendor/zugferd/zugferd.ps", __dir__)

  def self.available? = File.file?(PATH)

  # BaseEmbedder looks zugferd.ps up once per process; a test that looks
  # it up starts from scratch.
  def self.forget_lookup!
    embedder = Zugpferd::PDF::BaseEmbedder
    embedder.remove_instance_variable(:@found_zugferd_ps) if embedder.instance_variable_defined?(:@found_zugferd_ps)
  end
end
