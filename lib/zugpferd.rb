module Zugpferd
  class Error < StandardError; end

  # Raised when a reader finds a value that does not match its XML data type,
  # for example an amount of +1e3+ where +xsd:decimal+ is expected.
  class InvalidValueError < Error
    # Longest part of the raw value repeated in the message
    MAX_SHOWN = 40

    # @return [String] the business term, e.g. "BT-115"
    attr_reader :business_term
    # @return [String] the raw value from the XML
    attr_reader :value

    # @param business_term [String] the business term, e.g. "BT-115"
    # @param value [String] the raw value from the XML
    # @param expected [String] what the value should have been, e.g. "decimal"
    def initialize(business_term, value, expected)
      @business_term = business_term
      @value = value
      shown = value.length > MAX_SHOWN ? "#{value[0, MAX_SHOWN]}..." : value
      super("#{business_term} is not a valid #{expected}: #{shown.inspect}")
    end
  end

  # Raised when a reader misses a mandatory value, for example the amount
  # due for payment (BT-115) in a document that has monetary totals.
  class MissingValueError < Error
    # @return [String] the business term, e.g. "BT-115"
    attr_reader :business_term

    # @param business_term [String] the business term, e.g. "BT-115"
    # @param message [String] the message, if it should say more than that
    #   the value is missing
    def initialize(business_term, message = "#{business_term} is missing")
      @business_term = business_term
      super(message)
    end
  end
end

require_relative "zugpferd/model/billing_document"
require_relative "zugpferd/model/invoice"
require_relative "zugpferd/model/credit_note"
require_relative "zugpferd/model/corrected_invoice"
require_relative "zugpferd/model/self_billed_invoice"
require_relative "zugpferd/model/partial_invoice"
require_relative "zugpferd/model/prepayment_invoice"
require_relative "zugpferd/model/trade_party"
require_relative "zugpferd/model/postal_address"
require_relative "zugpferd/model/contact"
require_relative "zugpferd/model/line_item"
require_relative "zugpferd/model/item"
require_relative "zugpferd/model/price"
require_relative "zugpferd/model/monetary_totals"
require_relative "zugpferd/model/tax_breakdown"
require_relative "zugpferd/model/tax_subtotal"
require_relative "zugpferd/model/payment_instructions"
require_relative "zugpferd/model/allowance_charge"
require_relative "zugpferd/model/preceding_invoice"
require_relative "zugpferd/ubl/reader"
require_relative "zugpferd/ubl/writer"
require_relative "zugpferd/cii/reader"
require_relative "zugpferd/cii/writer"
