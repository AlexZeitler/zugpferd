require_relative "ubl/code_lists"
require_relative "cii/code_lists"

module Zugpferd
  # Whether a code is in its code list of EN 16931, read as the CEN
  # Schematron of a syntax reads it: whitespace around it does not count,
  # except in a MIME code (BR-CL-24), and case does not count in a VAT
  # exemption reason code (BR-CL-22). The writers and
  # {Outgoing} use it.
  module CodeList
    # The lists of each syntax, generated from its CEN Schematron by
    # bin/generate-code-lists
    LISTS = {"UBL" => UBL::CodeLists::CODES, "CII" => CII::CodeLists::CODES}.freeze

    # @param code [String, #to_s] the code as given
    # @param rule [String] the code list rule, e.g. "BR-CL-23"
    # @param syntax [String] "UBL" or "CII"
    # @return [Boolean] whether the Schematron of +syntax+ takes +code+
    def self.include?(code, rule, syntax)
      LISTS.fetch(syntax).fetch(rule).include?(normalize(code, rule))
    end

    # @return [String] +code+ as the Schematron compares it
    def self.normalize(code, rule)
      normalized = code.to_s
      normalized = normalized.strip unless rule == "BR-CL-24"
      normalized = normalized.upcase if rule == "BR-CL-22"
      normalized
    end
  end
end
