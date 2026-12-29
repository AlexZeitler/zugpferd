require "bigdecimal"
require_relative "collection"
require_relative "date_value"
require_relative "serializable"

module Zugpferd
  # The semantic data model of EN 16931-1: the business terms of a document
  # as written, without enforcing the business rules. To issue an invoice,
  # use Zugpferd::Outgoing.
  module Model
    # Shared behaviour for all billing document types (BG-0).
    #
    # Each including class must define a +TYPE_CODE+ constant that serves as
    # the default value for +type_code+.
    #
    # @example
    #   class Invoice
    #     include BillingDocument
    #     TYPE_CODE = "380"
    #   end
    module BillingDocument
      include Serializable

      # @return [String] BT-1 Invoice number
      # @return [Date] BT-2 Issue date
      # @return [Date, nil] BT-9 Payment due date
      # @return [String] BT-3 Invoice type code
      # @return [String] BT-5 Document currency code (default: "EUR")
      # @return [String, nil] BT-6 VAT accounting currency code
      # @return [Date, nil] BT-7 Value added tax point date
      # @return [String, nil] BT-8 Value added tax point date code, as in
      #   UNTDID 2005 ("3", "35" or "432"); the CII reader and writer translate
      #   the codes of UNTDID 2475 that CII uses
      # @return [Array<PrecedingInvoice>] BG-3 Preceding invoice references
      # @return [String, nil] BT-10 Buyer reference
      # @return [String, nil] BT-13 Purchase order reference
      # @return [String, nil] BT-15 Receiving advice reference
      # @return [String, nil] BT-16 Despatch advice reference
      # @return [String, nil] BT-17 Tender or lot reference
      # @return [Identifier, nil] BT-18 Invoiced object identifier, with its scheme (BT-18-1)
      # @return [String, nil] BT-24 Specification identifier
      # @return [String, nil] BT-23 Business process type
      # @return [Array<InvoiceNote>] BG-1 Invoice notes
      # @return [String, nil] BT-20 Payment terms
      # @return [Seller, nil] BG-4 Seller
      # @return [Buyer, nil] BG-7 Buyer
      # @return [Payee, nil] BG-10 Payee
      # @return [SellerTaxRepresentative, nil] BG-11 Seller tax representative party
      # @return [Delivery, nil] BG-13 Delivery information, with the invoicing
      #   period (BG-14) and the deliver to address (BG-15)
      # @return [Array<LineItem>] BG-25 Invoice lines
      # @return [TaxBreakdown, nil] BG-23 VAT breakdown
      # @return [MonetaryTotals, nil] BG-22 Document totals
      # @return [PaymentInstructions, nil] BG-16 Payment information
      # @return [Array<AllowanceCharge>] BG-20/BG-21 Document-level allowances and charges
      # @return [Array<AdditionalDocument>] BG-24 Additional supporting documents
      # @return [String, nil] BT-11 Project reference
      # @return [String, nil] BT-12 Contract reference
      # @return [String, nil] BT-14 Sales order reference
      # @return [String, nil] BT-19 Buyer accounting reference
      attr_accessor :number, :type_code,
        :currency_code, :tax_currency_code, :tax_point_date_code,
        :buyer_reference, :purchase_order_reference,
        :receiving_advice_reference, :despatch_advice_reference,
        :tender_or_lot_reference, :invoiced_object_identifier,
        :customization_id, :profile_id, :payment_terms, :seller, :buyer,
        :payee, :seller_tax_representative, :delivery,
        :tax_breakdown, :monetary_totals, :payment_instructions,
        :contract_reference, :seller_order_reference, :project_reference,
        :buyer_accounting_reference
      attr_reader :issue_date, :due_date, :tax_point_date,
        :notes, :line_items, :allowance_charges, :preceding_invoices, :additional_documents

      # @param number [String] BT-1 Invoice number
      # @param issue_date [Date, Time, DateTime, String] BT-2 Issue date
      # @param type_code [String] BT-3 Invoice type code (defaults to the class's TYPE_CODE)
      # @param currency_code [String] BT-5 Document currency code
      # @param rest [Hash] additional attributes set via accessors
      def initialize(number:, issue_date:, type_code: self.class::TYPE_CODE,
        currency_code: "EUR", **rest)
        @number = number
        self.issue_date = issue_date
        @type_code = type_code
        @currency_code = currency_code
        @notes = []
        @line_items = []
        @allowance_charges = []
        @preceding_invoices = []
        @additional_documents = []
        @tax_breakdown = nil
        rest.each { |k, v| public_send(:"#{k}=", v) }
      end

      def issue_date=(value)
        @issue_date = DateValue.coerce(:issue_date, value, required: true)
      end

      def due_date=(value)
        @due_date = DateValue.coerce(:due_date, value)
      end

      def tax_point_date=(value)
        @tax_point_date = DateValue.coerce(:tax_point_date, value)
      end

      def notes=(value)
        @notes = Collection.check(:notes, value)
      end

      def line_items=(value)
        @line_items = Collection.check(:line_items, value)
      end

      def allowance_charges=(value)
        @allowance_charges = Collection.check(:allowance_charges, value)
      end

      def preceding_invoices=(value)
        @preceding_invoices = Collection.check(:preceding_invoices, value)
      end

      def additional_documents=(value)
        @additional_documents = Collection.check(:additional_documents, value)
      end
    end
  end
end
