module Zugpferd
  module PDF
    class InMemoryEmbedder < BaseEmbedder
      RAM_XML_PATH = "%ram%/zugpferd/invoice.xml".freeze
      RAM_PDF_PATH = "%ram%/zugpferd/input.pdf".freeze

      # @param pdf [String, IO] PDF content, or an IO to read it from
      # @param xml [String] XML-String (UBL oder CII)
      # @param version [String] "2p1" (default), "2p0", "1p0", "rc"
      # @param conformance_level [String] "EN 16931" (default), "BASIC", etc.
      # @param xml_modified_at [Time] when the XML was last modified, for the
      #   ModDate of the embedded file. Default: now
      # @return [String] the PDF/A-3 as a binary String
      def embed(pdf:, xml:, version: "2p1", conformance_level: "EN 16931", xml_modified_at: Time.now)
        validate_params!(pdf, version, conformance_level, xml_modified_at)
        ensure_ghostscript!
        run_ghostscript(pdf, xml, version, conformance_level, xml_modified_at)
      end

      private

      def stdin_to_ram_ps_path = File.expand_path("stdin_to_ram.ps", __dir__)

      def validate_params!(pdf, version, conformance_level, xml_modified_at)
        if pdf.is_a?(String)
          raise ArgumentError, "PDF data is empty" if pdf.empty?
        elsif !pdf.respond_to?(:read)
          raise ArgumentError, "pdf must be a String or an IO, got #{pdf.class}"
        end

        validate_xml_modified_at!(xml_modified_at)
        validate_version!(version, conformance_level)
      end

      def run_ghostscript(pdf, xml, version, conformance_level, xml_modified_at)
        ensure_vendor_files!

        cmd = build_command(version, conformance_level, xml_modified_at)

        Open3.popen3(*cmd) do |stdin, stdout, stderr, wait_thread|
          [stdin, stdout, stderr].each(&:binmode)
          output_reader = Thread.new { stdout.read }
          error_reader = Thread.new { stderr.read }

          pdf_bytes = write_input(stdin, pdf, xml)
          output = output_reader.value
          errors = error_reader.value
          status = wait_thread.value

          raise ArgumentError, "PDF data is empty" if pdf_bytes&.zero?

          validate_ghostscript_result!(status, errors)

          unless output.start_with?("%PDF-")
            raise EmbedError, "Ghostscript did not produce a PDF:\n#{errors}"
          end

          output
        end
      end

      def write_input(stdin, pdf, xml)
        xml = xml.b
        stdin.write("#{xml.bytesize}\n", xml)
        if pdf.is_a?(String)
          stdin.write(pdf.b)
          pdf.bytesize
        else
          IO.copy_stream(pdf, stdin)
        end
      rescue Errno::EPIPE
        nil
      ensure
        stdin.close
      end

      def build_command(version, conformance_level, xml_modified_at)
        ghostscript_command(
          xml_file: RAM_XML_PATH,
          input_pdf: RAM_PDF_PATH,
          output: "-",
          version: version,
          conformance_level: conformance_level,
          xml_modified_at: xml_modified_at,
          options: ["-q", "-sstdout=%stderr"],
          preludes: [stdin_to_ram_ps_path]
        )
      end
    end
  end
end
