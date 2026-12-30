require_relative "billing_document"
require_relative "line_builder"
require_relative "seller_builder"
require_relative "buyer_builder"
require_relative "allowance_charge"
require_relative "vat_category"
require_relative "invoicing_period"
require_relative "deliver_to_address"
require_relative "payment_instructions"
require_relative "preceding_invoice"
require_relative "additional_document"
require_relative "invoice_note"
require_relative "payee"
require_relative "seller_tax_representative"

module Zugpferd
  module Outgoing
    # Collects a document for {BillingDocument.build}: the parties, lines,
    # allowances and charges are given in nested blocks, in the structure of
    # the invoice.
    #
    # The builder holds no rules. Each party, line, allowance, charge, VAT
    # category and period is created by its constructor where it is given,
    # so a wrong value fails at that line of the block. {#to_document} hands
    # everything to {BillingDocument.new}, which derives the totals.
    #
    # @example
    #   Zugpferd::Outgoing::BillingDocument.build(
    #     number: "RE-1", issue_date: Date.today,
    #     specification_identifier: Zugpferd::Outgoing::BillingDocument::EN16931
    #   ) do |invoice|
    #     invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
    #       seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
    #     end
    #     standard = invoice.vat_category("S", 19)
    #     invoice.line(id: "1", quantity: 10, unit_code: "C62", net_amount: "900.00",
    #                  net_price: "100.00", item_name: "Screws", vat_category: standard) do |line|
    #       line.allowance(amount: "100.00", reason: "Discount")
    #     end
    #   end
    class BillingDocumentBuilder
      # The attributes of {BillingDocument.new} that are no collection,
      # settable in the block as well
      attr_writer :number, :issue_date, :seller, :buyer, :payee, :seller_tax_representative, :type_code,
        :currency_code,
        :prepaid_amount, :rounding_amount, :tax_currency_code, :tax_amount_in_tax_currency,
        :invoicing_period, :due_date, :delivery_date, :deliver_to_address,
        :payment_instructions, :payment_terms, :specification_identifier, :business_process_type,
        :buyer_reference, :purchase_order_reference, :seller_order_reference, :contract_reference,
        :project_reference, :buyer_accounting_reference

      # @param attributes [Hash] attributes of {BillingDocument.new} that are
      #   no collection; lines, allowances, charges, VAT amounts, notes,
      #   preceding invoices and supporting documents are added in the block
      def initialize(**attributes)
        @type_code = "380"
        @currency_code = "EUR"
        @lines = []
        @allowance_charges = []
        @vat_amounts = {}
        @notes = []
        @preceding_invoices = []
        @additional_documents = []
        attributes.each { |name, value| public_send(:"#{name}=", value) }
      end

      # A VAT category, to be given to lines, allowances and charges.
      #
      # @param code [String] the category code, e.g. "S"
      # @param rate [BigDecimal, Integer, String, nil] the rate in percent
      # @param exemption_reasons [Hash] +exemption_reason:+ and +exemption_reason_code:+
      # @return [VatCategory]
      def vat_category(code, rate = nil, **exemption_reasons)
        VatCategory.new(code: code, rate: rate, **exemption_reasons)
      end

      # Sets the seller (BG-4), created when the block ends.
      #
      # @param attributes [Hash] attributes of {Seller.new}, which may also
      #   be set in the block
      # @yieldparam seller [SellerBuilder] to give the address, contact and
      #   identifiers
      # @return [Seller]
      # @raise [BusinessRuleError] as {Seller.new}
      def seller(**attributes)
        builder = SellerBuilder.new(**attributes)
        yield builder if block_given?
        @seller = builder.to_seller
      end

      # Sets the buyer (BG-7), created when the block ends.
      #
      # @param attributes [Hash] attributes of {Buyer.new}, which may also be
      #   set in the block
      # @yieldparam buyer [BuyerBuilder] to give the address, contact and
      #   identifier
      # @return [Buyer]
      # @raise [BusinessRuleError] as {Buyer.new}
      def buyer(**attributes)
        builder = BuyerBuilder.new(**attributes)
        yield builder if block_given?
        @buyer = builder.to_buyer
      end

      # Sets the payee (BG-10), if it is not the seller.
      #
      # @param attributes [Hash] attributes of {Payee.new}
      # @return [Payee]
      def payee(**attributes)
        @payee = Payee.new(**attributes)
      end

      # Sets the seller tax representative party (BG-11).
      #
      # @param name [String] BT-62
      # @param vat_identifier [String] BT-63
      # @param postal_address [Hash] attributes of {SellerTaxRepresentativeAddress.new} (BG-12)
      # @return [SellerTaxRepresentative]
      def seller_tax_representative(name:, vat_identifier:, postal_address:)
        @seller_tax_representative = SellerTaxRepresentative.new(name: name, vat_identifier: vat_identifier,
          postal_address: SellerTaxRepresentativeAddress.new(**postal_address))
      end

      # Adds a line (BG-25).
      #
      # @param attributes [Hash] attributes of {Line.new}, which may also be
      #   set in the block
      # @yieldparam line [LineBuilder] to give its allowances, charges and period
      # @return [Line]
      def line(**attributes)
        builder = LineBuilder.new(**attributes)
        yield builder if block_given?
        line = builder.to_line
        @lines << line
        line
      end

      # Adds a document level allowance (BG-20).
      #
      # @param attributes [Hash] attributes of {AllowanceCharge.new} but +charge+
      # @return [AllowanceCharge]
      def allowance(**attributes)
        add_allowance_charge(AllowanceCharge.new(charge: false, **attributes))
      end

      # Adds a document level charge (BG-21).
      #
      # @param attributes [Hash] attributes of {AllowanceCharge.new} but +charge+
      # @return [AllowanceCharge]
      def charge(**attributes)
        add_allowance_charge(AllowanceCharge.new(charge: true, **attributes))
      end

      # Gives the VAT amount (BT-117) of a category instead of deriving it,
      # e.g. as the ERP rounded it per line. {BillingDocument.new} checks it
      # against BR-CO-17.
      #
      # @param vat_category [VatCategory] the category, as given to the lines
      # @param amount [BigDecimal, Integer, String] the VAT amount
      # @return [VatCategory] +vat_category+
      def vat_amount(vat_category, amount)
        @vat_amounts[vat_category] = amount
        vat_category
      end

      # Sets the invoicing period (BG-14).
      #
      # @return [InvoicingPeriod]
      def invoicing_period(start_date: nil, end_date: nil)
        @invoicing_period = InvoicingPeriod.new(start_date: start_date, end_date: end_date)
      end

      # Sets the deliver to address (BG-15).
      #
      # @param attributes [Hash] attributes of {DeliverToAddress.new}
      # @return [DeliverToAddress]
      def deliver_to_address(**attributes)
        @deliver_to_address = DeliverToAddress.new(**attributes)
      end

      # Sets the payment instructions (BG-16).
      #
      # @param attributes [Hash] attributes of {PaymentInstructions.new}
      # @return [PaymentInstructions]
      def payment_instructions(**attributes)
        @payment_instructions = PaymentInstructions.new(**attributes)
      end

      # Adds an invoice note (BG-1).
      #
      # @param content [String] BT-22 the note
      # @param subject_code [String, nil] BT-21 its subject code, e.g. "AAI"
      # @return [InvoiceNote]
      def note(content:, subject_code: nil)
        note = InvoiceNote.new(content: content, subject_code: subject_code)
        @notes << note
        note
      end

      # Adds a preceding invoice reference (BG-3).
      #
      # @param attributes [Hash] attributes of {PrecedingInvoice.new}
      # @return [PrecedingInvoice]
      def preceding_invoice(**attributes)
        preceding = PrecedingInvoice.new(**attributes)
        @preceding_invoices << preceding
        preceding
      end

      # Adds a supporting document (BG-24).
      #
      # @param attributes [Hash] attributes of {AdditionalDocument.new}
      # @return [AdditionalDocument]
      def additional_document(**attributes)
        document = AdditionalDocument.new(**attributes)
        @additional_documents << document
        document
      end

      # @return [BillingDocument]
      # @raise [BusinessRuleError] as {BillingDocument.new}, e.g. without a
      #   line (BR-16)
      def to_document
        BillingDocument.new(
          number: @number, issue_date: @issue_date, seller: @seller, buyer: @buyer, payee: @payee,
          seller_tax_representative: @seller_tax_representative, lines: @lines,
          type_code: @type_code, currency_code: @currency_code, allowance_charges: @allowance_charges,
          prepaid_amount: @prepaid_amount, rounding_amount: @rounding_amount, vat_amounts: @vat_amounts,
          tax_currency_code: @tax_currency_code, tax_amount_in_tax_currency: @tax_amount_in_tax_currency,
          invoicing_period: @invoicing_period, due_date: @due_date, delivery_date: @delivery_date,
          deliver_to_address: @deliver_to_address, payment_instructions: @payment_instructions,
          payment_terms: @payment_terms, preceding_invoices: @preceding_invoices,
          additional_documents: @additional_documents,
          specification_identifier: @specification_identifier, business_process_type: @business_process_type, notes: @notes,
          buyer_reference: @buyer_reference, purchase_order_reference: @purchase_order_reference,
          seller_order_reference: @seller_order_reference, contract_reference: @contract_reference,
          project_reference: @project_reference, buyer_accounting_reference: @buyer_accounting_reference
        )
      end

      private

      def add_allowance_charge(entry)
        @allowance_charges << entry
        entry
      end
    end
  end
end
