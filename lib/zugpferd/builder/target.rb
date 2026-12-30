require_relative "../syntax/ubl"
require_relative "../syntax/cii"
require_relative "../syntax_binding"
require_relative "../pdf/profile"

module Zugpferd
  module Builder
    Target = Data.define(:name, :specification_identifier, :syntax, :pdf_profile)

    # What an outgoing document is issued for: a specification, stated in
    # BT-24, and the syntax it is written in, as one value. Decision 1 of
    # #116: an application knows its target before it sets the first value,
    # and specification and syntax depend on each other, ZUGFeRD exists in
    # CII only. One value allows the combinations that exist, nothing else.
    #
    # The name carries the version of the specification, as each version
    # has its own identifier and its own validator.
    #
    # @!attribute [r] name
    #   @return [Symbol] e.g. +:xrechnung_3_0_ubl+
    # @!attribute [r] specification_identifier
    #   @return [String] BT-24
    # @!attribute [r] syntax
    #   @return [SyntaxBinding] {SyntaxBinding::UBL_2_1} or {SyntaxBinding::CII_D16B}
    # @!attribute [r] pdf_profile
    #   @return [PDF::Profile, nil] the ZUGFeRD and Factur-X profile to embed
    #   with, see {BillingDocument#to_pdf}; nil for a target that is no PDF
    class Target
      # A target is one of {ALL}: nobody builds one of their own, not with
      # +new+, not with +[]+, and not as a changed copy (see {#with})
      private_class_method :new, :[]

      # BT-24 of EN 16931 without a CIUS, also of the ZUGFeRD profile EN 16931
      EN16931_ID = "urn:cen.eu:en16931:2017"

      # BT-24 of XRechnung 3.0, +XR-CIUS-ID+ of the XRechnung Schematron
      XRECHNUNG_3_0_ID = "#{EN16931_ID}#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0"

      # BT-24 of the XRechnung 3.0 extension, +XR-EXTENSION-ID+
      XRECHNUNG_3_0_EXTENSION_ID = "#{XRECHNUNG_3_0_ID}#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0"

      # BT-24 of Peppol BIS Billing 3.0
      PEPPOL_BILLING_3_0_ID = "#{EN16931_ID}#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0"

      # BT-24 of the ZUGFeRD and Factur-X profiles BASIC and EXTENDED
      ZUGFERD_BASIC_ID = "#{EN16931_ID}#compliant#urn:factur-x.eu:1p0:basic"
      ZUGFERD_EXTENDED_ID = "#{EN16931_ID}#conformant#urn:factur-x.eu:1p0:extended"

      # EN 16931 without a CIUS, in UBL
      EN16931_UBL = new(name: :en16931_ubl, specification_identifier: EN16931_ID, syntax: SyntaxBinding::UBL_2_1,
        pdf_profile: nil)

      # XRechnung 3.0 in UBL
      XRECHNUNG_3_0_UBL = new(name: :xrechnung_3_0_ubl, specification_identifier: XRECHNUNG_3_0_ID, syntax: SyntaxBinding::UBL_2_1,
        pdf_profile: nil)

      # XRechnung 3.0 in CII, also as a PDF with the ZUGFeRD profile XRECHNUNG
      XRECHNUNG_3_0_CII = new(name: :xrechnung_3_0_cii, specification_identifier: XRECHNUNG_3_0_ID, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_XRECHNUNG)

      # The XRechnung 3.0 extension in UBL
      XRECHNUNG_3_0_EXTENSION_UBL = new(name: :xrechnung_3_0_extension_ubl,
        specification_identifier: XRECHNUNG_3_0_EXTENSION_ID, syntax: SyntaxBinding::UBL_2_1, pdf_profile: nil)

      # The XRechnung 3.0 extension in CII
      XRECHNUNG_3_0_EXTENSION_CII = new(name: :xrechnung_3_0_extension_cii,
        specification_identifier: XRECHNUNG_3_0_EXTENSION_ID, syntax: SyntaxBinding::CII_D16B, pdf_profile: nil)

      # Peppol BIS Billing 3.0 in UBL
      PEPPOL_BILLING_3_0_UBL = new(name: :peppol_billing_3_0_ubl, specification_identifier: PEPPOL_BILLING_3_0_ID,
        syntax: SyntaxBinding::UBL_2_1, pdf_profile: nil)

      # The ZUGFeRD and Factur-X profile BASIC, CII as a PDF
      ZUGFERD_BASIC = new(name: :zugferd_basic, specification_identifier: ZUGFERD_BASIC_ID, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_BASIC)

      # The ZUGFeRD and Factur-X profile EN 16931, CII as a PDF
      ZUGFERD_EN16931 = new(name: :zugferd_en16931, specification_identifier: EN16931_ID, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_EN16931)

      # The ZUGFeRD and Factur-X profile EXTENDED, CII as a PDF
      ZUGFERD_EXTENDED = new(name: :zugferd_extended, specification_identifier: ZUGFERD_EXTENDED_ID, syntax: SyntaxBinding::CII_D16B,
        pdf_profile: PDF::Profile::ZUGFERD_2_1_EXTENDED)

      # The targets by name, the closed set
      ALL = [
        EN16931_UBL, XRECHNUNG_3_0_UBL, XRECHNUNG_3_0_CII, XRECHNUNG_3_0_EXTENSION_UBL, XRECHNUNG_3_0_EXTENSION_CII,
        PEPPOL_BILLING_3_0_UBL, ZUGFERD_BASIC, ZUGFERD_EN16931, ZUGFERD_EXTENDED
      ].to_h { |target| [target.name, target] }.freeze

      # @param target [Symbol, Target] a name of {ALL}, or a target
      # @return [Target]
      # @raise [ArgumentError] for nil or another name
      def self.fetch(target)
        return target if target.is_a?(Target)
        raise ArgumentError, "a document has a target, one of: #{ALL.keys.join(", ")}" if target.nil?

        ALL.fetch(target) do
          raise ArgumentError, "Unknown target #{target.inspect}, one of: #{ALL.keys.join(", ")}"
        end
      end

      # @return [Syntax::UBL::Serializer, Syntax::CII::Serializer]
      def serializer
        syntax.serializer
      end

      # @return [Syntax::UBL::Limits, Syntax::CII::Limits] what the syntax has no place for
      def limits
        syntax.limits
      end

      # @return [Boolean] whether the target is a PDF with the XML embedded
      def pdf?
        !pdf_profile.nil?
      end

      # A changed copy would be a target that does not exist, e.g.
      # XRechnung with another syntax
      #
      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a target is one of Target::ALL and cannot be changed; use Target.fetch"
      end
    end
  end
end
