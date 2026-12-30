require_relative "../specification"
require_relative "../syntax_binding"
require_relative "../pdf/profile"

module Zugpferd
  module Builder
    Target = Data.define(:specification, :syntax, :pdf_profile)

    # What a document is issued for: a {Specification}, stated in BT-24, and
    # the syntax it is written in, as one value. Decision 1 of #116: an
    # application knows its target before it sets the first value, and the
    # two depend on each other, ZUGFeRD exists in CII only. A closed set of
    # the combinations that exist.
    #
    # @example
    #   Zugpferd::Builder.build(target: Zugpferd::Builder::Target::XRECHNUNG_3_0_UBL, ...)
    #
    # @!attribute [r] specification
    #   @return [Specification]
    # @!attribute [r] syntax
    #   @return [SyntaxBinding]
    # @!attribute [r] pdf_profile
    #   @return [PDF::Profile, nil] the ZUGFeRD and Factur-X profile to embed
    #   with, see {BillingDocument#to_pdf}; nil for a target that is no PDF
    class Target
      # Nobody builds a target of their own
      private_class_method :new, :[]

      # EN 16931 without a CIUS, in UBL
      EN16931_UBL = new(specification: Specification::EN16931, syntax: SyntaxBinding::UBL_2_1, pdf_profile: nil)

      # XRechnung 3.0 in UBL
      XRECHNUNG_3_0_UBL = new(specification: Specification::XRECHNUNG_3_0, syntax: SyntaxBinding::UBL_2_1,
        pdf_profile: nil)

      # XRechnung 3.0 in CII, also as a PDF with the ZUGFeRD profile XRECHNUNG
      XRECHNUNG_3_0_CII = new(specification: Specification::XRECHNUNG_3_0, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_XRECHNUNG)

      # The XRechnung 3.0 extension in UBL
      XRECHNUNG_3_0_EXTENSION_UBL = new(specification: Specification::XRECHNUNG_3_0_EXTENSION,
        syntax: SyntaxBinding::UBL_2_1, pdf_profile: nil)

      # The XRechnung 3.0 extension in CII
      XRECHNUNG_3_0_EXTENSION_CII = new(specification: Specification::XRECHNUNG_3_0_EXTENSION,
        syntax: SyntaxBinding::CII_D16B, pdf_profile: nil)

      # Peppol BIS Billing 3.0 in UBL
      PEPPOL_BILLING_3_0_UBL = new(specification: Specification::PEPPOL_BILLING_3_0, syntax: SyntaxBinding::UBL_2_1,
        pdf_profile: nil)

      # The ZUGFeRD and Factur-X profile BASIC, CII as a PDF
      ZUGFERD_BASIC = new(specification: Specification::ZUGFERD_BASIC, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_BASIC)

      # The ZUGFeRD and Factur-X profile EN 16931, CII as a PDF
      ZUGFERD_EN16931 = new(specification: Specification::EN16931, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_EN16931)

      # The ZUGFeRD and Factur-X profile EXTENDED, CII as a PDF
      ZUGFERD_EXTENDED = new(specification: Specification::ZUGFERD_EXTENDED, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_EXTENDED)

      # Every target
      ALL = [
        EN16931_UBL, XRECHNUNG_3_0_UBL, XRECHNUNG_3_0_CII, XRECHNUNG_3_0_EXTENSION_UBL, XRECHNUNG_3_0_EXTENSION_CII,
        PEPPOL_BILLING_3_0_UBL, ZUGFERD_BASIC, ZUGFERD_EN16931, ZUGFERD_EXTENDED
      ].freeze

      # @return [Boolean] whether the target is a PDF with the XML embedded
      def pdf?
        !pdf_profile.nil?
      end

      # A changed copy would be a target that does not exist, e.g. ZUGFeRD in UBL
      #
      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a target is one of Target::ALL and cannot be changed"
      end

      # @return [String] e.g. "XRechnung 3.0 in UBL 2.1"
      def to_s
        "#{specification} in #{syntax}"
      end
    end
  end
end
