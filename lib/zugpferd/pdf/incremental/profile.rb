module Zugpferd
  module PDF
    module Incremental
      # The ZUGFeRD / Factur-X values that follow from the version and the
      # conformance level: file name, XMP namespace, prefix and so on. They
      # are the values the vendored zugferd.ps derives, so both embedders
      # write the same metadata.
      #
      # @!attribute [r] version
      #   @return [String] "2p1", "2p0", "1p0" or "rc"
      # @!attribute [r] conformance_level
      #   @return [String] e.g. "EN 16931"
      Profile = Data.define(:version, :conformance_level) do
        # @raise [ArgumentError] for a version or conformance level that
        #   {Embedder} does not accept either
        def initialize(version:, conformance_level:)
          unless Embedder::VERSIONS.include?(version)
            raise ArgumentError, "Unknown version: #{version}. Valid: #{Embedder::VERSIONS.join(", ")}"
          end

          if version != "rc"
            valid_levels = Embedder::CONFORMANCE_LEVELS.fetch(version)
            unless valid_levels.include?(conformance_level)
              raise ArgumentError,
                "Unknown conformance level '#{conformance_level}' for version #{version}. " \
                "Valid: #{valid_levels.join(", ")}"
            end
          end

          super
        end

        def factur_x?
          version == "2p1"
        end

        def xrechnung?
          conformance_level == "XRECHNUNG"
        end

        # @return [String] the attachment name, e.g. "factur-x.xml"
        def file_name
          case version
          when "rc", "1p0" then "ZUGFeRD-invoice.xml"
          when "2p0" then xrechnung? ? "xrechnung.xml" : "zugferd-invoice.xml"
          else xrechnung? ? "xrechnung.xml" : "factur-x.xml"
          end
        end

        # @return [String] the value of the ConformanceLevel property in the
        #   XMP. Like zugferd.ps, rc and 1p0 write BASIC for any level they
        #   do not have; {Embedder} does not check the level for rc.
        def xmp_conformance_level
          return conformance_level unless %w[rc 1p0].include?(version)

          %w[BASIC COMFORT EXTENDED].include?(conformance_level) ? conformance_level : "BASIC"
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

        def namespace_uri
          case version
          when "rc" then "urn:ferd:pdfa:invoice:rc#"
          when "1p0" then "urn:ferd:pdfa:CrossIndustryDocument:invoice:1p0#"
          when "2p0" then "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#"
          else "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#"
          end
        end

        def prefix
          factur_x? ? "fx" : "zf"
        end

        # @return [String] "Factur-X" or "ZUGFeRD", as used in the schema descriptions
        def family
          factur_x? ? "Factur-X" : "ZUGFeRD"
        end

        def schema_name
          "#{family} PDFA Extension Schema"
        end
      end
    end
  end
end
