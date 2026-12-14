require "open3"

module Zugpferd
  module PDF
    class BaseEmbedder
      VERSIONS = ["rc", "1p0", "2p0", "2p1"].freeze
      CONFORMANCE_LEVELS = {
        "2p1" => ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"],
        "2p0" => ["MINIMUM", "BASIC WL", "BASIC", "EN 16931", "EXTENDED", "XRECHNUNG"],
        "1p0" => ["BASIC", "COMFORT", "EXTENDED"]
      }.freeze

      class EmbedError < Zugpferd::Error; end
      class GhostscriptNotFound < Zugpferd::Error; end

      private

      def vendor_dir = File.expand_path("../../../vendor/zugferd", __dir__)

      def zugferd_ps_path
        @zugferd_ps_path ||= File.join(vendor_dir, "zugferd.ps")
      end

      def icc_profile_path
        @icc_profile_path ||= File.join(vendor_dir, "default_rgb.icc")
      end

      # Sets /AF in the Catalog where Ghostscript before 10.04.0 does not.
      def catalog_af_ps_path
        @catalog_af_ps_path ||= File.expand_path("catalog_af.ps", __dir__)
      end

      def ensure_ghostscript!
        _, _, status = Open3.capture3("gs", "--version")
        raise GhostscriptNotFound, "Ghostscript (gs) not found in PATH" unless status.success?
      rescue Errno::ENOENT
        raise GhostscriptNotFound, "Ghostscript (gs) not found in PATH"
      end

      def ensure_vendor_files!
        unless File.exist?(zugferd_ps_path)
          raise EmbedError, "zugferd.ps not found at #{zugferd_ps_path}. Run bin/setup-schemas."
        end

        unless File.exist?(icc_profile_path)
          raise EmbedError, "ICC profile not found at #{icc_profile_path}. Run bin/setup-schemas."
        end
      end

      def validate_version!(version, conformance_level)
        raise ArgumentError, "Unknown version: #{version}. Valid: #{VERSIONS.join(", ")}" unless VERSIONS.include?(version)

        if version != "rc"
          valid_levels = CONFORMANCE_LEVELS[version]
          unless valid_levels&.include?(conformance_level)
            raise ArgumentError,
                  "Unknown conformance level '#{conformance_level}' for version #{version}. " \
                    "Valid: #{valid_levels.join(", ")}"
          end
        end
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
        [
          "gs",
          *options,
          "-dBATCH", "-dNOPAUSE", "-dNOOUTERSAVE",
          "-sDEVICE=pdfwrite",
          "-dPDFA=3", "-dPDFACompatibilityPolicy=1",
          "-sColorConversionStrategy=RGB", "-sProcessColorModel=DeviceRGB",
          "--permit-file-read=#{icc_profile_path}",
          "-sZUGFeRDXMLFile=#{xml_file}",
          "-sZUGFeRDProfile=#{icc_profile_path}",
          "-sZUGFeRDVersion=#{version}",
          "-sZUGFeRDConformanceLevel=#{conformance_level}",
          # Without it zugferd.ps writes a fixed date of 2013 as ModDate
          "-sZUGFeRDDateTime=#{pdf_date(xml_modified_at)}",
          "-sOutputFile=#{output}",
          *preludes,
          zugferd_ps_path,
          catalog_af_ps_path,
          input_pdf,
        ]
      end
    end
  end
end
