module Zugpferd
  module PDF
    # The ZUGFeRD / Factur-X values that follow from the version and the
    # conformance level and that the embedders write in place of what the
    # vendored zugferd.ps writes.
    #
    # @!attribute [r] version
    #   @return [String] "2p1", "2p0", "1p0" or "rc"
    # @!attribute [r] conformance_level
    #   @return [String] e.g. "EN 16931"
    Profile = Data.define(:version, :conformance_level) do
      # @raise [ArgumentError] for a version or conformance level that
      #   {BaseEmbedder} does not accept either
      def initialize(version:, conformance_level:)
        unless BaseEmbedder::VERSIONS.include?(version)
          raise ArgumentError, "Unknown version: #{version}. Valid: #{BaseEmbedder::VERSIONS.join(", ")}"
        end

        if version != "rc"
          valid_levels = BaseEmbedder::CONFORMANCE_LEVELS.fetch(version)
          unless valid_levels.include?(conformance_level)
            raise ArgumentError,
              "Unknown conformance level '#{conformance_level}' for version #{version}. " \
              "Valid: #{valid_levels.join(", ")}"
          end
        end

        super
      end

      # @return [String] the value of the Version property in the XMP, as
      #   Mustangproject writes it. zugferd.ps writes 1p2 for XRECHNUNG,
      #   which Mustangproject's validator rejects.
      def version_value
        case version
        when "rc" then "RC"
        when "2p0" then "2p0"
        else "1.0"
        end
      end

      # @return [Symbol] the file specification's /AFRelationship. Factur-X
      #   1.07.2, 6.2.2: Data for MINIMUM and BASIC WL, whose XML carries
      #   less than the visible invoice; Alternative otherwise.
      def af_relationship
        %w[2p0 2p1].include?(version) && ["MINIMUM", "BASIC WL"].include?(conformance_level) ? :Data : :Alternative
      end
    end
  end
end
