require "open3"
require "tempfile"

module Zugpferd
  module PDF
    class Embedder < BaseEmbedder
      # @param pdf_path [String] Pfad zum Input-PDF
      # @param xml [String] XML-String (UBL oder CII)
      # @param output_path [String] Pfad zur Ausgabe-PDF
      # @param version [String] "2p1" (default), "2p0", "1p0", "rc"
      # @param conformance_level [String] "EN 16931" (default), "BASIC", etc.
      # @param xml_modified_at [Time] when the XML was last modified, for the
      #   ModDate of the embedded file. Default: now
      # @return [String] Pfad zur erzeugten PDF-Datei
      def embed(pdf_path:, xml:, output_path:, version: "2p1", conformance_level: "EN 16931", xml_modified_at: Time.now)
        validate_params!(pdf_path, version, conformance_level, xml_modified_at)
        ensure_ghostscript!

        xml_file = write_xml_tempfile(xml)
        begin
          run_ghostscript(pdf_path, xml_file.path, output_path, version, conformance_level, xml_modified_at)
        ensure
          xml_file.close!
        end

        output_path
      end

      private

      def validate_params!(pdf_path, version, conformance_level, xml_modified_at)
        raise ArgumentError, "PDF file not found: #{pdf_path}" unless File.exist?(pdf_path)

        validate_xml_modified_at!(xml_modified_at)
        validate_version!(version, conformance_level)
      end

      def write_xml_tempfile(xml)
        tmpfile = Tempfile.new(["zugferd", ".xml"])
        tmpfile.binmode
        tmpfile.write(xml)
        tmpfile.flush
        tmpfile
      end

      def run_ghostscript(pdf_path, xml_path, output_path, version, conformance_level, xml_modified_at)
        ensure_vendor_files!

        cmd = build_command(pdf_path, xml_path, output_path, version, conformance_level, xml_modified_at)
        stdout, stderr, status = Open3.capture3(*cmd)

        validate_ghostscript_result!(status, "#{stderr}#{stdout}")

        unless File.exist?(output_path)
          raise EmbedError, "Ghostscript did not produce output file: #{output_path}"
        end
      end

      def build_command(pdf_path, xml_path, output_path, version, conformance_level, xml_modified_at)
        ghostscript_command(
          xml_file: xml_path,
          input_pdf: pdf_path,
          output: output_path,
          version: version,
          conformance_level: conformance_level,
          xml_modified_at: xml_modified_at,
          options: ["--permit-file-read=#{xml_path}", "--permit-file-read=#{pdf_path}"]
        )
      end
    end
  end
end
