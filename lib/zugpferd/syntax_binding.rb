require_relative "ubl/mapping"
require_relative "cii/mapping"

module Zugpferd
  SyntaxBinding = Data.define(:name, :version, :roots)

  # A syntax binding of EN 16931 (EN 16931-3): how the business terms map to
  # one version of a syntax. A closed set: {UBL_2_1} and {CII_D16B}. Another
  # version of a syntax is another binding, so a constant of its own.
  #
  # It knows where a business term goes and what the syntax has no place
  # for, and which reader and serializer do that. What a value may be, e.g.
  # the code lists, is a rule, see {Rules}.
  #
  # @!attribute [r] name
  #   @return [String] "UBL" or "CII", for messages
  # @!attribute [r] version
  #   @return [String] the version of the syntax, e.g. "2.1", for messages
  # @!attribute [r] roots
  #   @return [Array<Array(String, String)>] the namespace and local name of
  #   each root element of the syntax
  class SyntaxBinding
    # Nobody builds a binding of their own
    private_class_method :new, :[]

    # UBL 2.1, as Invoice and CreditNote
    UBL_2_1 = new(name: "UBL", version: "2.1", roots: [
      [Zugpferd::UBL::Mapping::NS.fetch("ubl"), "Invoice"].freeze,
      [Zugpferd::UBL::Mapping::CN_NS.fetch("cn"), "CreditNote"].freeze
    ].freeze)

    # UN/CEFACT CII D16B, as CrossIndustryInvoice
    CII_D16B = new(name: "CII", version: "D16B",
      roots: [[Zugpferd::CII::Mapping::NS.fetch("rsm"), "CrossIndustryInvoice"].freeze].freeze)

    # Both, UBL first
    ALL = [UBL_2_1, CII_D16B].freeze

    # @param root [Nokogiri::XML::Element, nil] a root element
    # @return [SyntaxBinding, nil] the binding with that root element
    def self.for_root(root)
      ALL.find { |binding| binding.roots.include?([root.namespace&.href, root.name]) } if root
    end

    # @return [UBL::Reader, CII::Reader] a reader of the syntax
    def reader
      ubl? ? Zugpferd::UBL::Reader.new : Zugpferd::CII::Reader.new
    end

    # @return [Syntax::UBL::Serializer, Syntax::CII::Serializer]
    def serializer
      ubl? ? Syntax::UBL::Serializer.new : Syntax::CII::Serializer.new
    end

    # @return [Syntax::UBL::Limits, Syntax::CII::Limits] what the syntax has no place for
    def limits
      ubl? ? Syntax::UBL::Limits.new : Syntax::CII::Limits.new
    end

    # Compared by value, so that a copy (+dup+, +Marshal+) is the same binding
    #
    # @return [Boolean] whether this is {UBL_2_1}
    def ubl?
      self == UBL_2_1
    end

    # A binding is one of {ALL}; a changed copy would be another syntax
    #
    # @raise [NoMethodError] always
    def with(**)
      raise NoMethodError, "a syntax binding is one of SyntaxBinding::ALL and cannot be changed"
    end

    # @return [String] the name and version, e.g. "UBL 2.1"
    def to_s
      "#{name} #{version}"
    end
  end
end
