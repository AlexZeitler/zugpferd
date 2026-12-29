require "open3"
require_relative "profile"
require_relative "embed_error"
require_relative "../configuration"

module Zugpferd
  module PDF
    class BaseEmbedder
      VERSIONS = ["rc", "1p0", "2p0", "2p1"].freeze
      CONFORMANCE_LEVELS = {
        "2p1" => ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"],
        "2p0" => ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"],
        "1p0" => ["BASIC", "COMFORT", "EXTENDED"]
      }.freeze

      # The ICC's sRGB profile, for the PDF/A output intent of every
      # embedder. Freely licensed, unlike Ghostscript's AGPL profiles,
      # because it goes into every output PDF. See icc/NOTICE.
      SRGB_PROFILE_PATH = File.expand_path("icc/sRGB2014.icc", __dir__)

      # The Ghostscript whose zugferd.ps zugpferd is tested with.
      TESTED_GHOSTSCRIPT = "10.08.1"

      class GhostscriptNotFound < EmbedError; end

      # zugferd.ps belongs to Ghostscript and comes under its licence
      # (AGPL), so it is not part of the gem.
      #
      # @param zugferd_ps_path [String, Pathname, nil] the zugferd.ps to run.
      #   Default: {Configuration#zugferd_ps_path}. A path given either way
      #   is used as it is, and nothing is looked up. Without one: the
      #   zugferd.ps on Ghostscript's own search path, as Homebrew's
      #   Ghostscript installs it; Debian's and Ubuntu's do not
      def initialize(zugferd_ps_path: Zugpferd.configuration.zugferd_ps_path)
        @zugferd_ps_path = zugferd_ps_path&.to_s
      end

      # The zugferd.ps Ghostscript finds without a path, or nil. Looked up
      # once per process: it does not change while the process runs, and
      # many apps create an embedder per invoice. Two threads may both look
      # it up; they find the same file.
      #
      # @return [String, nil]
      def self.found_zugferd_ps
        return @found_zugferd_ps if defined?(@found_zugferd_ps)

        @found_zugferd_ps = ghostscripts_zugferd_ps
      end

      # Asks Ghostscript for the zugferd.ps on its search path, which
      # includes GS_LIB. -P- leaves out the current directory.
      def self.ghostscripts_zugferd_ps
        stdout, _, status = Open3.capture3("gs", "-q", "-dNODISPLAY", "-dBATCH", "-dNOPAUSE", "-P-",
          "-c", "(zugferd.ps) findlibfile { pop print } { pop } ifelse")
        stdout if status.success? && !stdout.empty?
      rescue Errno::ENOENT
        nil
      end

      private_class_method :ghostscripts_zugferd_ps

      private

      def zugferd_ps_path
        @zugferd_ps_path || BaseEmbedder.found_zugferd_ps
      end

      # Sets /AF in the Catalog where Ghostscript before 10.04.0 does not.
      def catalog_af_ps_path
        @catalog_af_ps_path ||= File.expand_path("catalog_af.ps", __dir__)
      end

      # Runs before zugferd.ps: corrects the XMP Version it writes.
      def xmp_version_ps_path
        @xmp_version_ps_path ||= File.expand_path("xmp_version.ps", __dir__)
      end

      # Runs after zugferd.ps: sets the /AFRelationship of the profile.
      def af_relationship_ps_path
        @af_relationship_ps_path ||= File.expand_path("af_relationship.ps", __dir__)
      end

      def ensure_ghostscript!
        _, _, status = Open3.capture3("gs", "--version")
        raise GhostscriptNotFound, "Ghostscript (gs) not found in PATH" unless status.success?
      rescue Errno::ENOENT
        raise GhostscriptNotFound, "Ghostscript (gs) not found in PATH"
      end

      def ensure_zugferd_ps!
        if zugferd_ps_path.nil?
          raise EmbedError, "No zugferd.ps found: Ghostscript has none of its own, and it is not part of zugpferd. " \
            "Set zugferd_ps_path: (or Zugpferd.configure) to the zugferd.ps of your Ghostscript " \
            "(zugpferd is tested with #{TESTED_GHOSTSCRIPT}'s), " \
            "or use IncrementalEmbedder for a PDF that already meets PDF/A"
        end
        return if File.file?(zugferd_ps_path)

        raise EmbedError, "zugferd.ps not found at #{zugferd_ps_path}"
      end

      def validate_version!(version, conformance_level)
        Profile.new(version: version, conformance_level: conformance_level)
      end

      def validate_xml_modified_at!(xml_modified_at)
        return if xml_modified_at.is_a?(Time)

        raise ArgumentError, "xml_modified_at must be a Time, got #{xml_modified_at.class}"
      end

      def validate_ghostscript_result!(status, output)
        return if status.success?

        raise EmbedError, "Ghostscript failed (exit #{status.exitstatus}):\n#{output}"
      end

      # A date as PDF writes it (ISO 32000-1, 7.9.4), e.g. D:20240615123045+02'00'
      def pdf_date(time)
        hours, minutes = (time.utc_offset.abs / 60).divmod(60)
        sign = time.utc_offset.negative? ? "-" : "+"

        time.strftime("D:%Y%m%d%H%M%S") + format("%s%02d'%02d'", sign, hours, minutes)
      end

      def ghostscript_command(xml_file:, input_pdf:, output:, version:, conformance_level:, xml_modified_at:,
                              options: [], preludes: [])
        profile = Profile.new(version: version, conformance_level: conformance_level)
        [
          "gs",
          *options,
          "-dBATCH", "-dNOPAUSE", "-dNOOUTERSAVE",
          "-sDEVICE=pdfwrite",
          "-dPDFA=3", "-dPDFACompatibilityPolicy=1",
          "-sColorConversionStrategy=RGB", "-sProcessColorModel=DeviceRGB",
          "--permit-file-read=#{SRGB_PROFILE_PATH}",
          "-sZUGFeRDXMLFile=#{xml_file}",
          "-sZUGFeRDProfile=#{SRGB_PROFILE_PATH}",
          "-sZUGFeRDVersion=#{version}",
          "-sZUGFeRDConformanceLevel=#{conformance_level}",
          # Without it zugferd.ps writes a fixed date of 2013 as ModDate
          "-sZUGFeRDDateTime=#{pdf_date(xml_modified_at)}",
          "-sZugpferdVersionData=#{profile.version_value}",
          "-sZugpferdAFRelationship=#{profile.af_relationship}",
          "-sOutputFile=#{output}",
          *preludes,
          xmp_version_ps_path,
          zugferd_ps_path,
          catalog_af_ps_path,
          af_relationship_ps_path,
          input_pdf,
        ]
      end
    end
  end
end
