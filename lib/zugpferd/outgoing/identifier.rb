require_relative "checked_copy"

module Zugpferd
  module Outgoing
    Identifier = Data.define(:value, :scheme)

    # An identifier of an outgoing document with the scheme it belongs to,
    # the data type "Identifier" of EN 16931-1, e.g. a seller identifier
    # (BT-29) or an electronic address (BT-34).
    #
    # It exists apart from {Model::Identifier} so that {Outgoing} uses no
    # class of {Model}: as a Data class it is frozen and compared by its
    # values, so two parties with the same identifiers are equal.
    #
    # @!attribute [r] value
    #   @return [String] the identifier
    # @!attribute [r] scheme
    #   @return [String, nil] the identification scheme identifier, e.g. an
    #   ISO 6523 ICD code such as "0088", or "EM" for an electronic address
    class Identifier
      include CheckedCopy

      # @param value [String] the identifier
      # @param scheme [String, nil] the identification scheme identifier
      def initialize(value:, scheme: nil)
        super
      end

      # @return [Model::Identifier]
      def to_identifier
        Model::Identifier.new(value: value, scheme: scheme)
      end
    end
  end
end
