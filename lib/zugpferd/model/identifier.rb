require_relative "serializable"

module Zugpferd
  module Model
    # An identifier with the scheme it belongs to, the data type "Identifier"
    # of EN 16931-1, section 6.5.6, Table 20.
    #
    # @example
    #   Identifier.new(value: "4000001123452", scheme: "0088")
    #   Identifier.new(value: "0721-880X", scheme: "IB", scheme_version: "88")
    class Identifier
      include Serializable

      # @return [String] the identifier
      # @return [String, nil] the identification scheme identifier, e.g. an
      #   ISO 6523 ICD code such as "0088", or "EM" for an electronic address
      # @return [String, nil] the version of the identification scheme. Of
      #   the identifiers of EN 16931 only the item classification identifier
      #   has one (BT-158-2)
      attr_accessor :value, :scheme, :scheme_version

      # @param value [String] the identifier
      # @param scheme [String, nil] the identification scheme identifier
      # @param scheme_version [String, nil] the version of the scheme
      def initialize(value:, scheme: nil, scheme_version: nil)
        @value = value
        @scheme = scheme
        @scheme_version = scheme_version
      end
    end
  end
end
