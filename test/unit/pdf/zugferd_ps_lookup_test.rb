require "test_helper"
require "zugpferd/pdf"
require "minitest/mock"

# How the Ghostscript embedders find zugferd.ps without a path. Needs no
# Ghostscript: what it would answer is stubbed.
class ZugferdPsLookupTest < Minitest::Test
  BaseEmbedder = Zugpferd::PDF::BaseEmbedder

  def setup
    ZugferdPs.forget_lookup!
  end

  def teardown
    ZugferdPs.forget_lookup!
    Zugpferd.reset_configuration!
  end

  def test_an_explicit_path_skips_the_lookup
    BaseEmbedder.stub(:found_zugferd_ps, -> { flunk "looked up zugferd.ps" }) do
      embedder = Zugpferd::PDF::Embedder.new(zugferd_ps_path: "/opt/zugferd/zugferd.ps")

      assert_equal "/opt/zugferd/zugferd.ps", embedder.send(:zugferd_ps_path)
    end
  end

  def test_a_configured_path_skips_the_lookup
    Zugpferd.configure { |config| config.zugferd_ps_path = "/opt/zugferd/zugferd.ps" }

    BaseEmbedder.stub(:found_zugferd_ps, -> { flunk "looked up zugferd.ps" }) do
      assert_equal "/opt/zugferd/zugferd.ps", Zugpferd::PDF::InMemoryEmbedder.new.send(:zugferd_ps_path)
    end
  end

  def test_looks_up_once_per_process
    lookups = 0
    BaseEmbedder.stub(:ghostscripts_zugferd_ps, -> {
      lookups += 1
      "/usr/share/ghostscript/lib/zugferd.ps"
    }) do
      2.times { Zugpferd::PDF::Embedder.new.send(:zugferd_ps_path) }
      Zugpferd::PDF::InMemoryEmbedder.new.send(:zugferd_ps_path)
    end

    assert_equal 1, lookups
  end

  # As on Debian and Ubuntu: that Ghostscript has none is remembered too.
  def test_remembers_that_ghostscript_has_none
    lookups = 0
    BaseEmbedder.stub(:ghostscripts_zugferd_ps, -> {
      lookups += 1
      nil
    }) do
      2.times { assert_nil Zugpferd::PDF::Embedder.new.send(:zugferd_ps_path) }
    end

    assert_equal 1, lookups
  end
end
