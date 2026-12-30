require_relative "specifications"
require_relative "code_list"

module Zugpferd
  # How a rule applies to a document, by its specification identifier
  # (BT-24): as fatal, so that the recipient's validator rejects the
  # document, or as a warning or information it reports.
  #
  # Why it exists: a CIUS changes the level of some rules of EN 16931.
  # KoSIT validates an XRechnung with the unit codes of BR-CL-23 as a
  # warning, and the XRechnung extension with codes such as XR01 that no CEN
  # code list has. And the rules of Peppol that XRechnung adopted, such as
  # PEPPOL-EN16931-R040, are fatal for an XRechnung only. Refusing more than
  # the specification does would block invoices that are valid; refusing
  # less would let through invoices the recipient rejects.
  #
  # The levels of the XRechnung identifiers are generated from KoSIT's
  # validator configuration and the XRechnung Schematron, see
  # {Specifications}. Any other identifier is validated with the CEN
  # Schematron alone: its rules are fatal, and a rule of Peppol, which it
  # does not have, is a warning where values contradict each other.
  module Specification
    # The levels, from the one that makes a document invalid
    LEVELS = %i[fatal warning information].freeze

    # The rules whose level or code list differs between specification
    # identifiers. {Outgoing} checks them where the document is created,
    # when its identifier is known, not where a value is given
    DEPENDENT_RULES = Specifications::XRECHNUNG.values.flat_map do |specification|
      specification[:levels].keys + specification[:code_lists].keys
    end.uniq.freeze

    # @param identifier [String, nil] the specification identifier (BT-24)
    # @param rule [String] e.g. "BR-CL-23" or "PEPPOL-EN16931-R040"
    # @return [Symbol] the level of +rule+ for +identifier+, see {LEVELS}
    def self.level(identifier, rule)
      specification = Specifications::XRECHNUNG[identifier]
      return specification[:levels].fetch(rule, :fatal) if specification

      rule.start_with?("PEPPOL-") ? :warning : :fatal
    end

    # Checks a code against its code list as the validator of +identifier+
    # does: against the list of CEN, or for the XRechnung extension and CVD
    # against the list of the XRechnung rule that takes the place of the
    # CEN rule, e.g. BR-DEX-04 with XR01 to XR03 for BR-CL-10.
    #
    # @param identifier [String, nil] the specification identifier (BT-24)
    # @param code [String, #to_s] the code as it is written
    # @param rule [String] the code list rule of CEN, e.g. "BR-CL-10"
    # @param syntaxes [Array<String>] the syntaxes whose CEN lists count,
    #   "UBL" and "CII" for {Outgoing}, which can be written in either
    # @return [Array(String, Symbol), nil] the rule the code breaks and its
    #   level, or nil if the code passes
    def self.code_finding(identifier, code, rule, syntaxes)
      return nil if syntaxes.all? { |syntax| CodeList.include?(code, rule, syntax) }

      replacement, list = Specifications::XRECHNUNG.dig(identifier, :code_lists, rule)
      if replacement && !Specifications::LISTS.fetch(list).include?(CodeList.normalize(code, rule))
        return [replacement, :fatal]
      end

      [rule, level(identifier, rule)]
    end
  end
end
