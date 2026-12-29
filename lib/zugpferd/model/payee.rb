require_relative "serializable"

module Zugpferd
  module Model
    # Payee (BG-10): who receives the payment when that is not the seller,
    # e.g. a factoring company.
    #
    # @example
    #   Payee.new(name: "Factoring AG", identifier: Identifier.new(value: "4000001123452", scheme: "0088"))
    class Payee
      include Serializable

      # @return [String] BT-59 Payee name
      # @return [Identifier, nil] BT-60 Payee identifier, with its scheme (BT-60-1)
      # @return [Identifier, nil] BT-61 Payee legal registration identifier, with its scheme (BT-61-1)
      attr_accessor :name, :identifier, :legal_registration_id

      # @param name [String] BT-59 Payee name
      # @param rest [Hash] additional attributes set via accessors
      def initialize(name:, **rest)
        @name = name
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
