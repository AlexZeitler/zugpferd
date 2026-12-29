require_relative "serializable"

module Zugpferd
  module Model
    # Payment card information (BG-18): the card the buyer pays with. UBL
    # allows one per document (UBL-SR-54).
    #
    # @example
    #   PaymentCard.new(account_id: "123456******1234", holder_name: "Max Mustermann")
    class PaymentCard
      include Serializable

      # @return [String, nil] BT-87 Payment card primary account number,
      #   which EN 16931 requires in BG-18. Card payment security standards
      #   allow no more than its first six and last four digits in an
      #   invoice (BR-51)
      # @return [String, nil] BT-88 Payment card holder name. The writers
      #   raise if the card number (BT-87) is missing
      # @return [String, nil] the card network, no term of EN 16931: UBL
      #   requires cbc:NetworkID in cac:CardAccount, CII has no place for it
      attr_accessor :account_id, :holder_name, :network_id

      # @param attrs [Hash] attributes set via accessors
      def initialize(**attrs)
        attrs.each { |k, v| public_send(:"#{k}=", v) }
      end
    end
  end
end
