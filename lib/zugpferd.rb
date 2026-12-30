module Zugpferd
  class Error < StandardError; end

  # Raised when a reader finds a value that does not match its XML data type,
  # for example an amount of +1e3+ where +xsd:decimal+ is expected.
  class InvalidValueError < Error
    # Longest part of a text from the XML repeated in the message
    MAX_SHOWN = 40

    # @return [String] the business term, e.g. "BT-115"
    attr_reader :business_term
    # @return [String] the raw value from the XML, or, for a finding of a
    #   strict writer, the value as written
    attr_reader :value

    # Shortens text from the XML for a message, so that a value of a million
    # characters does not end up in a log.
    #
    # @param text [String] text from the XML
    # @return [String] +text+, cut after {MAX_SHOWN} characters
    def self.shorten(text)
      (text.length > MAX_SHOWN) ? "#{text[0, MAX_SHOWN]}..." : text
    end

    # @param business_term [String] the business term, e.g. "BT-115"
    # @param value [String] the raw value from the XML, or, for a finding of
    #   a strict writer, the value as written
    # @param expected [String] what the value should have been, e.g. "decimal"
    def initialize(business_term, value, expected)
      @business_term = business_term
      @value = value
      super("#{business_term} is not a valid #{expected}: #{self.class.shorten(value).inspect}")
    end
  end

  # Raised by a writer with +strict: true+ for the values it would otherwise
  # write so that the document fails the Schematron, all of them at once:
  # an invoice with three unrounded amounts raises once, with three findings.
  class StrictError < Error
    # Most findings repeated in the message. One unrounded line amount brings
    # the totals and the VAT breakdown along, so an invoice of a few hundred
    # lines would put hundreds of findings into one log line
    MAX_SHOWN = 5

    # @return [Array<InvalidValueError>] one finding per value, in the order
    #   the writer came across them, each with its business term and value.
    #   The findings are not raised on their own
    attr_reader :findings

    # The message shows the first {MAX_SHOWN} findings and the number of the
    # others, e.g. "... (and 412 more, see #findings)".
    #
    # @param findings [Array<InvalidValueError>] at least one finding
    def initialize(findings)
      @findings = findings
      message = findings.first(MAX_SHOWN).map(&:message).join("; ")
      others = findings.size - MAX_SHOWN
      message += " ... (and #{others} more, see #findings)" if others.positive?
      super(message)
    end
  end

  # Raised when a reader finds one business term at two places of the XML
  # with values that contradict each other, for example the item price base
  # quantity (BT-149) of a CII invoice at the net and at the gross price.
  # Each value on its own is valid.
  class ConflictingValueError < Error
    # @return [String] the business term, e.g. "BT-149"
    attr_reader :business_term
    # @return [Hash{String => String}] the place of each value, as the
    #   message names it, and the raw value from the XML
    attr_reader :values

    # @param business_term [String] the business term, e.g. "BT-149"
    # @param values [Hash{String => String}] place => raw value from the
    #   XML, e.g. <tt>{ "the net price" => "500", "the gross price" => "1" }</tt>
    def initialize(business_term, values)
      @business_term = business_term
      @values = values
      shown = values.map { |place, value| "#{InvalidValueError.shorten(value).inspect} at #{place}" }
      super("#{business_term} conflicts: #{shown.join(", ")}")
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

  # Raised for XML with a document type declaration, see {XmlInput}
  class DoctypeError < Error
    def initialize(message = "The XML has a document type declaration (DOCTYPE), which no invoice in UBL or CII has")
      super
    end
  end

  # Raised when data for an outgoing document breaks a business rule of
  # EN 16931, where the data is given and before anything is written, for
  # example a line net amount of 10.005 (BR-DEC-23). It names the rule, so
  # that the caller can look it up, and the business term.
  #
  # @example
  #   begin
  #     Zugpferd::Builder::Line.new(net_amount: "10.005", ...)
  #   rescue Zugpferd::BusinessRuleError => e
  #     e.rules         # => ["BR-DEC-23"]
  #     e.business_term # => "BT-131"
  #   end
  class BusinessRuleError < Error
    # @return [Array<String>] the rules, e.g. ["BR-DEC-23"]. More than one if
    #   EN 16931 states the same rule for several places, e.g. the rate of a
    #   VAT category for a line, an allowance and a charge. Empty if EN 16931
    #   requires the value by its cardinality only, which has no rule number,
    #   e.g. the card number (BT-87) in the payment card information (BG-18)
    attr_reader :rules
    # @return [String] the business term or group, e.g. "BT-131"
    attr_reader :business_term
    # @return [String, nil] the value as given, if the rule is about one
    attr_reader :value

    # @param rules [Array<String>] the rules, e.g. ["BR-DEC-23"]
    # @param business_term [String] the business term or group, e.g. "BT-131"
    # @param requirement [String] what the rule requires, e.g. "an amount
    #   has at most two decimals"
    # @param value [String, nil] the value as given
    def initialize(rules, business_term, requirement, value = nil)
      @rules = rules
      @business_term = business_term
      @value = value
      message = "#{business_term}: #{requirement}"
      message += " (#{rules.join(", ")})" unless rules.empty?
      message += ", got #{InvalidValueError.shorten(value).inspect}" if value
      super(message)
    end
  end

  # Raised when a writer has no place for a value, for example a second
  # preceding invoice (BG-3) in CII. Without the value the XML would still be
  # valid, so nobody would notice that it is missing. No XML is written.
  #
  # @example
  #   begin
  #     Zugpferd::CII::Writer.new.write(document)
  #   rescue Zugpferd::UnwritableValueError => e
  #     e.business_term # => "BG-3"
  #     e.ways_out      # => ["keep one and name the others in the note (BT-22)", "write UBL"]
  #   end
  class UnwritableValueError < Error
    # @return [String] the business term or group that would be lost, e.g.
    #   "BG-3", or "BT-85 and BT-86" if both would be
    attr_reader :business_term
    # @return [SyntaxBinding] the syntax that was to be written
    attr_reader :syntax
    # @return [String] why the value cannot be written
    attr_reader :limit
    # @return [Array<String>] what the caller can do, each on its own is enough
    attr_reader :ways_out

    # @param business_term [String] the business term or group, e.g. "BG-3"
    # @param syntax [SyntaxBinding] {SyntaxBinding::UBL_2_1} or {SyntaxBinding::CII_D16B}
    # @param limit [String] why the value cannot be written
    # @param ways_out [Array<String>] what the caller can do
    def initialize(business_term, syntax:, limit:, ways_out:)
      @business_term = business_term
      @syntax = syntax
      @limit = limit
      @ways_out = ways_out
      super("Cannot write #{business_term} to #{syntax.name}: #{limit}. Either #{ways_out.join(", or ")}")
    end
  end
end

require_relative "zugpferd/configuration"
require_relative "zugpferd/syntax_binding"
require_relative "zugpferd/specification"
require_relative "zugpferd/model/billing_document"
require_relative "zugpferd/model/invoice"
require_relative "zugpferd/model/credit_note"
require_relative "zugpferd/model/corrected_invoice"
require_relative "zugpferd/model/self_billed_invoice"
require_relative "zugpferd/model/partial_invoice"
require_relative "zugpferd/model/prepayment_invoice"
require_relative "zugpferd/model/document_types"
require_relative "zugpferd/model/identifier"
require_relative "zugpferd/model/invoice_note"
require_relative "zugpferd/model/seller"
require_relative "zugpferd/model/buyer"
require_relative "zugpferd/model/payee"
require_relative "zugpferd/model/seller_tax_representative"
require_relative "zugpferd/model/seller_address"
require_relative "zugpferd/model/buyer_address"
require_relative "zugpferd/model/seller_tax_representative_address"
require_relative "zugpferd/model/deliver_to_address"
require_relative "zugpferd/model/invoicing_period"
require_relative "zugpferd/model/delivery"
require_relative "zugpferd/model/seller_contact"
require_relative "zugpferd/model/buyer_contact"
require_relative "zugpferd/model/line_item"
require_relative "zugpferd/model/line_allowance_charge"
require_relative "zugpferd/model/item"
require_relative "zugpferd/model/item_attribute"
require_relative "zugpferd/model/price"
require_relative "zugpferd/model/monetary_totals"
require_relative "zugpferd/model/tax_breakdown"
require_relative "zugpferd/model/tax_subtotal"
require_relative "zugpferd/model/credit_transfer"
require_relative "zugpferd/model/payment_card"
require_relative "zugpferd/model/direct_debit"
require_relative "zugpferd/model/payment_instructions"
require_relative "zugpferd/model/allowance_charge"
require_relative "zugpferd/model/preceding_invoice"
require_relative "zugpferd/model/additional_document"
require_relative "zugpferd/builder"
require_relative "zugpferd/document"
require_relative "zugpferd/syntax/ubl"
require_relative "zugpferd/syntax/cii"
require_relative "zugpferd/conversion/converter"
require_relative "zugpferd/ubl/reader"
require_relative "zugpferd/ubl/writer"
require_relative "zugpferd/cii/reader"
require_relative "zugpferd/cii/writer"
