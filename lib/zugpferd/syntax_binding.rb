require_relative "ubl/mapping"
require_relative "cii/mapping"
require_relative "ubl/code_lists"
require_relative "cii/code_lists"

module Zugpferd
  SyntaxBinding = Data.define(:name, :roots)

  # A syntax EN 16931 is bound to, UBL or CII (EN 16931-3), as a closed
  # set: {UBL} and {CII}, no other.
  #
  # Why it exists: a syntax decides where a business term goes, what a
  # document has no place for, which code lists its Schematron reads and
  # which reader reads it. Passed around as "UBL" or :ubl, each of these
  # became a branch on a string. Here each is asked of the binding, and a
  # misspelt syntax fails where it is named, not where it is compared.
  #
  # @!attribute [r] name
  #   @return [String] "UBL" or "CII", for messages
  # @!attribute [r] roots
  #   @return [Array<Array(String, String)>] the namespace and local name of
  #   each root element of the syntax
  class SyntaxBinding
    # The bindings are {UBL} and {CII}: nobody builds one of their own
    private_class_method :new, :[]

    # UBL 2.1, as Invoice and CreditNote
    UBL = new(name: "UBL", roots: [
      [Zugpferd::UBL::Mapping::NS.fetch("ubl"), "Invoice"],
      [Zugpferd::UBL::Mapping::CN_NS.fetch("cn"), "CreditNote"]
    ].freeze)

    # UN/CEFACT CII D16B, as CrossIndustryInvoice
    CII = new(name: "CII", roots: [[Zugpferd::CII::Mapping::NS.fetch("rsm"), "CrossIndustryInvoice"]].freeze)

    # Both, UBL first
    ALL = [UBL, CII].freeze

    # @param namespace_uri [String, nil] the namespace of a root element
    # @param local_name [String, nil] its local name
    # @return [SyntaxBinding, nil] the binding with that root element
    def self.for_root(namespace_uri, local_name)
      ALL.find { |binding| binding.roots.include?([namespace_uri, local_name]) }
    end

    # @return [Class] the reader of the syntax
    def reader
      ubl? ? Zugpferd::UBL::Reader : Zugpferd::CII::Reader
    end

    # @return [Syntax::UBL::Serializer, Syntax::CII::Serializer]
    def serializer
      ubl? ? Syntax::UBL::Serializer.new : Syntax::CII::Serializer.new
    end

    # @return [Syntax::UBL::Limits, Syntax::CII::Limits] what the syntax has no place for
    def limits
      ubl? ? Syntax::UBL::Limits.new : Syntax::CII::Limits.new
    end

    # @return [Hash{String => Array<String>}] the codes of each code list
    #   rule of EN 16931, as the CEN Schematron of the syntax has them
    def code_lists
      ubl? ? Zugpferd::UBL::CodeLists::CODES : Zugpferd::CII::CodeLists::CODES
    end

    # A binding is one of {ALL}; a changed copy would be another syntax
    #
    # @raise [NoMethodError] always
    def with(**)
      raise NoMethodError, "a syntax binding is UBL or CII and cannot be changed"
    end

    # @return [String] the name
    def to_s
      name
    end

    private

    # The one place that tells the two apart
    def ubl?
      equal?(UBL)
    end
  end
end
