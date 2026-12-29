require_relative "serializable"

module Zugpferd
  module Model
    # An identifier with the scheme it belongs to, the data type "Identifier"
    # of EN 16931-1, section 6.5.6, Table 20.
    #
    # @example
    #   Identifier.new(value: "4000001123452", scheme: "0088")
    class Identifier
      include Serializable

      # @return [String] the identifier
      # @return [String, nil] the identification scheme identifier, e.g. an
      #   ISO 6523 ICD code such as "0088", or "EM" for an electronic address
      attr_accessor :value, :scheme

      # @param value [String] the identifier
      # @param scheme [String, nil] the identification scheme identifier
      def initialize(value:, scheme: nil)
        @value = value
        @scheme = scheme
      end
    end
  end
end
