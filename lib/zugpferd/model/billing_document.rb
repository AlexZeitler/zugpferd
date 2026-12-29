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
      # @return [Date, nil] BT-72 Actual delivery date
      # @return [DeliverToAddress, nil] BG-15 Deliver to address
      # @return [Array<PrecedingInvoice>] BG-3 Preceding invoice references
      # @return [Date, nil] BT-73 Invoicing period start date
      # @return [Date, nil] BT-74 Invoicing period end date
      # @return [String, nil] BT-10 Buyer reference
      # @return [String, nil] BT-13 Purchase order reference
      # @return [String, nil] BT-24 Specification identifier
      # @return [String, nil] BT-23 Business process type
      # @return [String, nil] BT-22 Invoice note
      # @return [String, nil] BT-20 Payment terms
      # @return [Seller, nil] BG-4 Seller
      # @return [Buyer, nil] BG-7 Buyer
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
                    :currency_code, :tax_currency_code, :deliver_to_address,
                    :buyer_reference, :purchase_order_reference,
                    :customization_id, :profile_id, :note, :payment_terms, :seller, :buyer,
                    :tax_breakdown, :monetary_totals, :payment_instructions,
                    :contract_reference, :seller_order_reference, :project_reference,
                    :buyer_accounting_reference
      attr_reader :issue_date, :due_date, :delivery_date,
                  :invoicing_period_start_date, :invoicing_period_end_date,
                  :line_items, :allowance_charges, :preceding_invoices, :additional_documents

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

      def delivery_date=(value)
        @delivery_date = DateValue.coerce(:delivery_date, value)
      end

      def invoicing_period_start_date=(value)
        @invoicing_period_start_date = DateValue.coerce(:invoicing_period_start_date, value)
      end

      def invoicing_period_end_date=(value)
        @invoicing_period_end_date = DateValue.coerce(:invoicing_period_end_date, value)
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
