require "open3"

module Zugpferd
  module Validation
    class MustangValidator
      # Frozen; a missing member raises ArgumentError.
      Result = Data.define(:valid, :output)

      CONTAINER_NAME = "zugpferd-mustang"
      IMAGE = "zugpferd-mustang:latest"

      # @param pdf_path [String] Pfad zur PDF-Datei
      # @return [Result]
      def validate(pdf_path)
        pdf_path = File.expand_path(pdf_path)
        dir = File.dirname(pdf_path)
        filename = File.basename(pdf_path)

        cmd = [
          "docker", "run", "--rm",
          "-v", "#{dir}:/data:ro",
          IMAGE,
          "--action", "validate",
          "--source", "/data/#{filename}",
        ]

        stdout, stderr, status = Open3.capture3(*cmd)
        output = "#{stdout}#{stderr}".strip

        Result.new(valid: status.success? && self.class.valid_output?(output), output: output)
      end

      # Mustang's exit code only follows the XML part: an invalid PDF/A
      # still exits 0. The report has a summary per part (pdf, xml) and
      # one overall; all of them must say valid.
      #
      # @param output [String] Mustang's report
      # @return [Boolean]
      def self.valid_output?(output)
        statuses = output.scan(/<summary status="([^"]*)"/).flatten
        statuses.any? && statuses.all?("valid")
      end

      # @return [Boolean] true wenn das Docker-Image vorhanden ist
      def available?
        _, _, status = Open3.capture3("docker", "image", "inspect", IMAGE)
        status.success?
      rescue Errno::ENOENT
        false
      end
    end
  end
end
