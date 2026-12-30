require_relative "syntax_binding"

module Zugpferd
  Specification = Data.define(:name, :identifier, :syntaxes)

  # A specification an invoice names in BT-24: EN 16931 itself, or a CIUS or
  # extension of it, with the syntaxes it exists in. A closed set of those
  # zugpferd knows. An invoice someone else wrote may name any other, so a
  # reader keeps BT-24 as a String and {.for} returns nil for it.
  #
  # @!attribute [r] name
  #   @return [String] for messages, e.g. "XRechnung 3.0"
  # @!attribute [r] identifier
  #   @return [String] BT-24
  # @!attribute [r] syntaxes
  #   @return [Array<SyntaxBinding>] the syntaxes it exists in
  class Specification
    # Nobody builds a specification of their own
    private_class_method :new, :[]

    # EN 16931 without a CIUS, also the ZUGFeRD and Factur-X profile EN 16931
    EN16931 = new(name: "EN 16931", identifier: "urn:cen.eu:en16931:2017", syntaxes: SyntaxBinding::ALL)

    # XRechnung 3.0, +XR-CIUS-ID+ of the XRechnung Schematron
    XRECHNUNG_3_0 = new(name: "XRechnung 3.0", syntaxes: SyntaxBinding::ALL,
      identifier: "#{EN16931.identifier}#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0")

    # The extension of XRechnung 3.0, +XR-EXTENSION-ID+
    XRECHNUNG_3_0_EXTENSION = new(name: "XRechnung 3.0 extension", syntaxes: SyntaxBinding::ALL,
      identifier: "#{XRECHNUNG_3_0.identifier}#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0")

    # The CVD profile of XRechnung 3.0 for clean vehicles, +XR-CVD-ID+. There is
    # no target to build one: {Builder} does not hold all it needs
    XRECHNUNG_3_0_CVD = new(name: "XRechnung 3.0 CVD", syntaxes: SyntaxBinding::ALL,
      identifier: "#{XRECHNUNG_3_0.identifier}#compliant#urn:xeinkauf.de:kosit:xrechnung:cvd_0.9")

    # Peppol BIS Billing 3.0
    PEPPOL_BILLING_3_0 = new(name: "Peppol BIS Billing 3.0", syntaxes: [SyntaxBinding::UBL_2_1].freeze,
      identifier: "#{EN16931.identifier}#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0")

    # The ZUGFeRD and Factur-X profiles, which exist in CII only. MINIMUM and
    # BASIC WL are no invoices of EN 16931: zugpferd reads them, and there is
    # no target to build one
    ZUGFERD_MINIMUM = new(name: "ZUGFeRD MINIMUM", identifier: "urn:factur-x.eu:1p0:minimum",
      syntaxes: [SyntaxBinding::CII_D16B].freeze)
    ZUGFERD_BASIC_WL = new(name: "ZUGFeRD BASIC WL", identifier: "urn:factur-x.eu:1p0:basicwl",
      syntaxes: [SyntaxBinding::CII_D16B].freeze)
    ZUGFERD_BASIC = new(name: "ZUGFeRD BASIC", syntaxes: [SyntaxBinding::CII_D16B].freeze,
      identifier: "#{EN16931.identifier}#compliant#urn:factur-x.eu:1p0:basic")
    ZUGFERD_EXTENDED = new(name: "ZUGFeRD EXTENDED", syntaxes: [SyntaxBinding::CII_D16B].freeze,
      identifier: "#{EN16931.identifier}#conformant#urn:factur-x.eu:1p0:extended")

    # Every specification zugpferd knows
    ALL = [
      EN16931, XRECHNUNG_3_0, XRECHNUNG_3_0_EXTENSION, XRECHNUNG_3_0_CVD, PEPPOL_BILLING_3_0,
      ZUGFERD_MINIMUM, ZUGFERD_BASIC_WL, ZUGFERD_BASIC, ZUGFERD_EXTENDED
    ].freeze

    # @param identifier [String, nil] BT-24 as an invoice states it
    # @return [Specification, nil] nil for one zugpferd does not know
    def self.for(identifier)
      ALL.find { |specification| specification.identifier == identifier.to_s.strip }
    end

    # @param syntax [SyntaxBinding]
    # @return [Boolean] whether the specification exists in +syntax+
    def exists_in?(syntax)
      syntaxes.include?(syntax)
    end

    # @raise [NoMethodError] always, see {ALL}
    def with(**)
      raise NoMethodError, "a specification is one of Specification::ALL and cannot be changed"
    end

    # @return [String] the name
    def to_s
      name
    end
  end
end
