require "bigdecimal"

module Zugpferd
  # Converts model values into the text of XML elements for the writers.
  module ValueFormatter
    # Most decimals of an amount (BR-DEC-01 to BR-DEC-28). No business rule
    # limits those of a price, a quantity or a percentage.
    AMOUNT_DECIMALS = 2

    private

    # Like {#format_decimal}, for an amount. A writer with +strict: true+
    # records a finding for one that is no decimal or has more decimals than
    # an amount may have, such as an unrounded 10.005, and writes it all the
    # same; see {#raise_strict_findings}.
    #
    # @param business_term [String] the business term, for the finding
    def format_amount(value, business_term)
      text = format_decimal(value)
      return text unless @strict

      decimal = BigDecimal(text, exception: false)
      return text if decimal && decimal == decimal.round(AMOUNT_DECIMALS)

      @strict_findings << InvalidValueError.new(business_term, text, "amount of at most #{AMOUNT_DECIMALS} decimals")
      text
    end

    # Returns +code+ as it is. A writer with +strict: true+ records a finding
    # for a code that is not in the code list of +rule+, such as "Stk" as a
    # unit code, as the Schematron of EN 16931 would reject it, and writes it
    # all the same; see {#raise_strict_findings}. Like the Schematron it
    # ignores whitespace around the code, except for MIME codes (BR-CL-24),
    # and case for VAT exemption reasons (BR-CL-22). The lists are those of
    # the writer's syntax, in its +CODE_LISTS+.
    #
    # @param code [String, nil] the code; nil is not checked
    # @param rule [String] the code list rule, e.g. "BR-CL-23"
    # @param business_term [String] the business term, for the finding
    def format_code(code, rule, business_term)
      return code unless @strict && code

      normalized = code.to_s
      normalized = normalized.strip unless rule == "BR-CL-24"
      normalized = normalized.upcase if rule == "BR-CL-22"
      return code if self.class::CODE_LISTS.fetch(rule).include?(normalized)

      @strict_findings << InvalidValueError.new(business_term, code.to_s, "code of #{rule}")
      code
    end

    # The currency of an amount: one the model states, as a reader found it,
    # checked like any code (BR-CL-03), else the invoice currency (BT-5).
    # That one is checked once as BT-5 (BR-CL-04), not again at every amount
    # that falls back to it.
    #
    # @param currency_code [String, nil] the currency the model states
    # @param invoice_currency_code [String] BT-5
    # @param business_term [String] the business term of the amount, for the finding
    def format_currency(currency_code, invoice_currency_code, business_term)
      return invoice_currency_code if currency_code.nil?

      format_code(currency_code, "BR-CL-03", business_term)
    end

    # Raises the findings {#format_amount} and {#format_code} recorded, all
    # in one error. A writer empties +@strict_findings+ before it writes a
    # document and calls this when it has written it.
    #
    # @raise [StrictError] if there is at least one finding
    def raise_strict_findings
      raise StrictError.new(@strict_findings) unless @strict_findings.empty?
    end

    # The business term of a value of an allowance or charge, of the
    # document ({Model::AllowanceCharge}) or of a line
    # ({Model::LineAllowanceCharge}); both classes name their terms
    def allowance_charge_term(allowance_charge, attribute)
      terms = allowance_charge.charge? ? allowance_charge.class::CHARGE_TERMS : allowance_charge.class::ALLOWANCE_TERMS
      terms.fetch(attribute)
    end

    # Writes a BigDecimal or a Float in plain notation without trailing zeros,
    # e.g. 100.50 as "100.5", 100.00 as "100" and 1.0e-05 as "0.00001". Other
    # values are written with +to_s+.
    #
    # A Float is written with its first 15 significant digits (Float::DIG),
    # the ones it is exact to: 0.1 + 0.2 as "0.3" and not as
    # "0.30000000000000004".
    #
    # @raise [ArgumentError] if the value is NaN or infinite
    def format_decimal(value)
      decimal = case value
                when BigDecimal then value
                when Float then value.finite? ? BigDecimal(value, Float::DIG) : value
                else return value.to_s
                end
      raise ArgumentError, "Cannot write #{value} as a decimal" unless decimal.finite?

      decimal.to_s("F").sub(/\.?0+$/, "")
    end
    # Also +ValueFormatter.format_decimal+, for the JSON of the models
    # (Model::Serializable), so that it writes a decimal as the writers do
    module_function :format_decimal
  end
end
