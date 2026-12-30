module Zugpferd
  module PDF
    # A ZUGFeRD / Factur-X profile to embed an invoice with: a version and a
    # conformance level, as a closed set of the combinations that exist,
    # e.g. {ZUGFERD_2_1_EN16931}. The embedders take one as +profile:+.
    #
    # The values that follow from it are what the PDF states: the
    # Ghostscript embedders write {#version_value} and {#af_relationship} in
    # place of what the vendored zugferd.ps writes. {IncrementalEmbedder}
    # writes all of them, the others as zugferd.ps derives them, so every
    # embedder writes the same metadata.
    #
    # @!attribute [r] version
    #   @return [String] the version as zugferd.ps reads it, "2p1", "2p0",
    #   "1p0" or "rc"
    # @!attribute [r] conformance_level
    #   @return [String] the conformance level as zugferd.ps reads it, e.g.
    #   "EN 16931"
    Profile = Data.define(:version, :conformance_level) do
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
      #   do not have; {BaseEmbedder} does not check the level for rc.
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
        (%w[2p0 2p1].include?(version) && ["MINIMUM", "BASIC WL"].include?(conformance_level)) ? :Data : :Alternative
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

    class Profile
      # A profile is one of {ALL}: nobody builds one of their own, not with
      # +new+, not with +[]+, and not as a changed copy (see {#with})
      private_class_method :new, :[]

      # ZUGFeRD 2.1, which is Factur-X 1.0
      ZUGFERD_2_1_MINIMUM = new(version: "2p1", conformance_level: "MINIMUM")
      ZUGFERD_2_1_BASIC_WL = new(version: "2p1", conformance_level: "BASIC WL")
      ZUGFERD_2_1_BASIC = new(version: "2p1", conformance_level: "BASIC")
      ZUGFERD_2_1_EN16931 = new(version: "2p1", conformance_level: "EN 16931")
      ZUGFERD_2_1_EXTENDED = new(version: "2p1", conformance_level: "EXTENDED")
      ZUGFERD_2_1_XRECHNUNG = new(version: "2p1", conformance_level: "XRECHNUNG")

      # ZUGFeRD 2.0
      ZUGFERD_2_0_MINIMUM = new(version: "2p0", conformance_level: "MINIMUM")
      ZUGFERD_2_0_BASIC_WL = new(version: "2p0", conformance_level: "BASIC WL")
      ZUGFERD_2_0_BASIC = new(version: "2p0", conformance_level: "BASIC")
      ZUGFERD_2_0_EN16931 = new(version: "2p0", conformance_level: "EN 16931")
      ZUGFERD_2_0_EXTENDED = new(version: "2p0", conformance_level: "EXTENDED")
      ZUGFERD_2_0_XRECHNUNG = new(version: "2p0", conformance_level: "XRECHNUNG")

      # ZUGFeRD 1.0
      ZUGFERD_1_0_BASIC = new(version: "1p0", conformance_level: "BASIC")
      ZUGFERD_1_0_COMFORT = new(version: "1p0", conformance_level: "COMFORT")
      ZUGFERD_1_0_EXTENDED = new(version: "1p0", conformance_level: "EXTENDED")

      # The ZUGFeRD release candidate
      ZUGFERD_RC_BASIC = new(version: "rc", conformance_level: "BASIC")
      ZUGFERD_RC_COMFORT = new(version: "rc", conformance_level: "COMFORT")
      ZUGFERD_RC_EXTENDED = new(version: "rc", conformance_level: "EXTENDED")

      # Every profile, the closed set
      ALL = [
        ZUGFERD_2_1_MINIMUM, ZUGFERD_2_1_BASIC_WL, ZUGFERD_2_1_BASIC, ZUGFERD_2_1_EN16931, ZUGFERD_2_1_EXTENDED,
        ZUGFERD_2_1_XRECHNUNG,
        ZUGFERD_2_0_MINIMUM, ZUGFERD_2_0_BASIC_WL, ZUGFERD_2_0_BASIC, ZUGFERD_2_0_EN16931, ZUGFERD_2_0_EXTENDED,
        ZUGFERD_2_0_XRECHNUNG,
        ZUGFERD_1_0_BASIC, ZUGFERD_1_0_COMFORT, ZUGFERD_1_0_EXTENDED,
        ZUGFERD_RC_BASIC, ZUGFERD_RC_COMFORT, ZUGFERD_RC_EXTENDED
      ].freeze

      # @param profile [Object]
      # @return [Profile] +profile+
      # @raise [ArgumentError] if it is none of {ALL}, e.g. a String
      def self.check(profile)
        return profile if ALL.include?(profile)

        raise ArgumentError, "profile must be one of Zugpferd::PDF::Profile::ALL, e.g. " \
          "Zugpferd::PDF::Profile::ZUGFERD_2_1_EN16931, got #{profile.inspect}"
      end

      # A changed copy would be a profile that does not exist
      #
      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a profile is one of Profile::ALL and cannot be changed"
      end
    end
  end
end
