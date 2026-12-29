module Zugpferd
  # Defaults for the whole application, e.g. from a Rails initializer:
  #
  #   # config/initializers/zugpferd.rb
  #   Zugpferd.configure do |config|
  #     config.zugferd_ps_path = Rails.root.join("vendor/zugferd/zugferd.ps")
  #   end
  #
  # Its members are every setting there is. It is immutable: {Zugpferd.configure}
  # builds a new one, so a thread sees either the old settings or the new
  # ones. A keyword argument still wins for one object, e.g.
  # +Zugpferd::PDF::Embedder.new(zugferd_ps_path: ...)+.
  #
  # @!attribute [r] zugferd_ps_path
  #   @return [String, Pathname, nil] Ghostscript's zugferd.ps for
  #     {PDF::Embedder} and {PDF::InMemoryEmbedder}. nil: the one
  #     Ghostscript finds on its own search path
  Configuration = Data.define(:zugferd_ps_path) do
    # Data passes positional arguments as keywords too, so this gives
    # every member its default however the configuration is built.
    def initialize(zugferd_ps_path: nil)
      super(zugferd_ps_path:)
    end
  end

  # What {Zugpferd.configure} yields: a setter for each member of
  # {Configuration}, so the block reads like any configure block while the
  # configuration itself stays immutable.
  class Configuration::Builder
    # @param configuration [Configuration] the settings to start from
    def initialize(configuration)
      @settings = configuration.to_h
    end

    # @return [String, Pathname, nil]
    def zugferd_ps_path
      @settings[:zugferd_ps_path]
    end

    # @param path [String, Pathname, nil]
    def zugferd_ps_path=(path)
      @settings[:zugferd_ps_path] = path
    end

    # @return [Configuration]
    def build
      Configuration.new(**@settings)
    end
  end

  # @return [Configuration] the defaults of the whole application
  def self.configuration
    @configuration ||= Configuration.new
  end

  # Changes the settings the block sets and keeps the others.
  #
  # @yieldparam config [Configuration::Builder]
  # @return [Configuration] the new configuration
  def self.configure
    builder = Configuration::Builder.new(configuration)
    yield builder
    @configuration = builder.build
  end

  # Back to the defaults, e.g. between tests.
  def self.reset_configuration!
    @configuration = Configuration.new
  end
end
