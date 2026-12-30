require "bigdecimal"
require_relative "amount"
require_relative "invoicing_period"
require_relative "line"
require_relative "allowance_charge"
require_relative "seller"
require_relative "buyer"
require_relative "deliver_to_address"
require_relative "payment_instructions"
require_relative "preceding_invoice"
require_relative "additional_document"
require_relative "invoice_note"
require_relative "checked_copy"
require_relative "type_check"
require_relative "target"
require_relative "syntax_adapter"

module Zugpferd
  module Outgoing
    # What {BillingDocument.build} returns: the document and its warnings.
    # It destructures as a pair, +document, warnings = build(...)+.
    #
    # @!attribute [r] document
    #   @return [BillingDocument]
    # @!attribute [r] warnings
    #   @return [Array] what the validator of the target reports but accepts
    Built = Data.define(:document, :warnings) do
      # @return [Array] +[document, warnings]+, for multiple assignment
      def to_ary
        [document, warnings]
      end
    end

    BillingDocument = Data.define(
      :number, :issue_date, :seller, :buyer, :lines, :type_code, :currency_code, :allowance_charges,
      :prepaid_amount, :rounding_amount, :vat_amounts, :tax_currency_code, :tax_amount_in_tax_currency,
      :invoicing_period, :due_date, :delivery_date, :deliver_to_address, :payment_instructions, :payment_terms,
      :preceding_invoices, :additional_documents, :target, :profile_id, :notes,
      :buyer_reference, :purchase_order_reference, :seller_order_reference, :contract_reference,
      :project_reference, :buyer_accounting_reference
    )

    # An invoice or credit note to be issued, with its totals and its VAT
    # breakdown derived from its lines, allowances and charges. Which of the
    # two it is follows from the type code (BT-3).
    #
    # Why it exists: in EN 16931 most totals follow from other values: the
    # sum of the line net amounts (BT-106) from the lines, the VAT breakdown
    # (BG-23) from the VAT categories of the lines, allowances and charges,
    # the amount due (BT-115) from the totals before it. Given by hand, each
    # can contradict the values it follows from, and the recipient's
    # validator rejects the invoice (BR-CO-10 to BR-CO-16, BR-CO-18, x-01,
    # x-08).
    #
    # Benefit: each of these values has one source. The caller gives the
    # lines, allowances, charges, the paid amount (BT-113) and the rounding
    # amount (BT-114); the rest is derived. With every amount at two
    # decimals (see {Amount}), the sums are exact.
    #
    # The VAT amount of each category (BT-117) is the taxable amount times
    # the rate, rounded to two decimals half up, as BR-CO-17 states it. The
    # caller may give it per category instead, e.g. when the ERP rounds the
    # VAT per line: see +vat_amounts+.
    #
    # Every value is of a class of {Outgoing}, none of {Model}: each applies
    # its rules where it is created, so a broken rule raises there, one at a
    # time. {#to_billing_document} converts the document to the {Model} one
    # that the writers write.
    #
    # @example
    #   document = Zugpferd::Outgoing::BillingDocument.new(
    #     number: "RE-1", issue_date: Date.today, seller: seller, buyer: buyer,
    #     lines: [Zugpferd::Outgoing::Line.new(
    #       id: "1", quantity: 1, unit_code: "C62", net_amount: "100.00", net_price: "100.00",
    #       item_name: "Consulting", vat_category: Zugpferd::Outgoing::VatCategory.standard(19)
    #     )]
    #   )
    #   xml = Zugpferd::UBL::Writer.new.write(document)
    #
    # It is a Data class, see {CheckedCopy}. The derived values are methods,
    # not members, so that they cannot be given.
    #
    # @!attribute [r] number
    #   @return [String] BT-1 invoice number
    # @!attribute [r] issue_date
    #   @return [Date] BT-2 issue date
    # @!attribute [r] seller
    #   @return [Seller] BG-4 seller
    # @!attribute [r] buyer
    #   @return [Buyer] BG-7 buyer
    # @!attribute [r] lines
    #   @return [Array<Line>] BG-25 lines, at least one
    # @!attribute [r] type_code
    #   @return [String] BT-3 type code (default: "380"); a credit note code
    #   such as "381" makes the document a credit note
    # @!attribute [r] currency_code
    #   @return [String] BT-5 invoice currency code (default: "EUR"), the
    #   currency of every amount but BT-111
    # @!attribute [r] allowance_charges
    #   @return [Array<AllowanceCharge>] BG-20/BG-21 document level allowances and charges
    # @!attribute [r] prepaid_amount
    #   @return [BigDecimal, nil] BT-113 paid amount
    # @!attribute [r] rounding_amount
    #   @return [BigDecimal, nil] BT-114 rounding amount
    # @!attribute [r] vat_amounts
    #   @return [Hash{VatCategory => BigDecimal}] BT-117 VAT category tax
    #   amount as the caller gives it, for some or all categories, frozen.
    #   It may differ from the taxable amount times the rate by less than
    #   1.00 (BR-CO-17), and must be 0 for a category without a rate or at 0
    # @!attribute [r] tax_currency_code
    #   @return [String, nil] BT-6 VAT accounting currency code
    # @!attribute [r] tax_amount_in_tax_currency
    #   @return [BigDecimal, nil] BT-111 VAT total in the VAT accounting
    #   currency: it needs the exchange rate, which the invoice does not hold
    # @!attribute [r] invoicing_period
    #   @return [InvoicingPeriod, nil] BG-14 invoicing period
    # @!attribute [r] due_date
    #   @return [Date, nil] BT-9 payment due date
    # @!attribute [r] delivery_date
    #   @return [Date, nil] BT-72 actual delivery date
    # @!attribute [r] deliver_to_address
    #   @return [DeliverToAddress, nil] BG-15 deliver to address
    # @!attribute [r] payment_instructions
    #   @return [PaymentInstructions, nil] BG-16 payment instructions
    # @!attribute [r] payment_terms
    #   @return [String, nil] BT-20 payment terms
    # @!attribute [r] preceding_invoices
    #   @return [Array<PrecedingInvoice>] BG-3 preceding invoices
    # @!attribute [r] additional_documents
    #   @return [Array<AdditionalDocument>] BG-24 supporting documents
    # @!attribute [r] target
    #   @return [Target] what the document is issued for: the specification,
    #   which sets BT-24, and the syntax; see {Target}
    # @!attribute [r] profile_id
    #   @return [String, nil] BT-23 business process type
    # @!attribute [r] notes
    #   @return [Array<InvoiceNote>] BG-1 invoice notes, frozen
    # @!attribute [r] buyer_reference
    #   @return [String, nil] BT-10 buyer reference
    # @!attribute [r] purchase_order_reference
    #   @return [String, nil] BT-13 purchase order reference
    # @!attribute [r] seller_order_reference
    #   @return [String, nil] BT-14 sales order reference
    # @!attribute [r] contract_reference
    #   @return [String, nil] BT-12 contract reference
    # @!attribute [r] project_reference
    #   @return [String, nil] BT-11 project reference
    # @!attribute [r] buyer_accounting_reference
    #   @return [String, nil] BT-19 buyer accounting reference
    class BillingDocument
      include CheckedCopy

      # How far a VAT category tax amount (BT-117) given by the caller may
      # lie from the taxable amount times the rate: less than this, as the
      # UBL Schematron of BR-CO-17 checks it (the CII one also takes 1.00)
      VAT_AMOUNT_SLACK = BigDecimal(1)

      # Builds a document in nested blocks, in the structure of the invoice:
      # the parties with their addresses, the lines with their allowances
      # and charges. Each value is checked where it is given, as with
      # {.new}; see {BillingDocumentBuilder}.
      #
      # @example
      #   document = Zugpferd::Outgoing::BillingDocument.build(number: "RE-1", issue_date: Date.today) do |invoice|
      #     invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
      #       seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
      #     end
      #     invoice.buyer(name: "Buyer AG") do |buyer|
      #       buyer.postal_address(country_code: "DE", city_name: "Munich", postal_zone: "80331")
      #     end
      #     standard = Zugpferd::Outgoing::VatCategory.standard(19)
      #     invoice.line(id: "1", quantity: 10, unit_code: "C62", net_amount: "900.00",
      #                  net_price: "100.00", item_name: "Screws", vat_category: standard) do |line|
      #       line.allowance(amount: "100.00", reason: "Discount")
      #     end
      #     invoice.charge(amount: "4.99", vat_category: standard, reason: "Freight")
      #   end
      #
      # It returns the document and its warnings as a pair, decision 3 of
      # #116: a warning is a result, not a by-product, and a caller who writes
      # only +document = build(...)+ holds a {Built} and notices at the next
      # step. {.new} returns the document alone.
      #
      # @example
      #   document, warnings = Zugpferd::Outgoing::BillingDocument.build(target: :xrechnung_3_0_ubl, ...) do |invoice|
      #     # ...
      #   end
      #
      # @param attributes [Hash] attributes of {.new} that are no collection
      # @yieldparam invoice [BillingDocumentBuilder]
      # @return [Built] the document and its warnings, which destructures
      #   as +document, warnings = ...+
      # @raise [BusinessRuleError] where a value breaks a rule, and as {.new}
      # @raise [UnwritableValueError] where a value has no place in the
      #   syntax of the target, e.g. a second preceding invoice in CII
      def self.build(**attributes)
        builder = BillingDocumentBuilder.new(**attributes)
        yield builder if block_given?
        document = builder.to_document
        Built.new(document: document, warnings: document.warnings)
      end

      # @raise [BusinessRuleError] if there is no line (BR-16), if BT-111,
      #   BT-113, BT-114 or a given BT-117 has more than two decimals, if a
      #   category and rate comes with two exemption reasons (x-01), or if a
      #   given BT-117 breaks BR-CO-17
      # @raise [ArgumentError] if a value is not of its class, or if
      #   +vat_amounts+ names a VAT category that no line, allowance or
      #   charge has
      def initialize(target:, number:, issue_date:, seller:, buyer:, lines:, type_code: "380", currency_code: "EUR",
        allowance_charges: [], prepaid_amount: nil, rounding_amount: nil, vat_amounts: {},
        tax_currency_code: nil, tax_amount_in_tax_currency: nil, invoicing_period: nil,
        due_date: nil, delivery_date: nil, deliver_to_address: nil, payment_instructions: nil,
        payment_terms: nil, preceding_invoices: [], additional_documents: [],
        profile_id: nil, notes: [], buyer_reference: nil,
        purchase_order_reference: nil, seller_order_reference: nil, contract_reference: nil,
        project_reference: nil, buyer_accounting_reference: nil)
        target = Target.fetch(target)
        lines = TypeCheck.check_all(:lines, lines, Line)
        raise BusinessRuleError.new(["BR-16"], "BG-25", "an invoice has at least one line") if lines.empty?

        super(
          number: number, issue_date: issue_date,
          seller: TypeCheck.check(:seller, seller, Seller), buyer: TypeCheck.check(:buyer, buyer, Buyer),
          lines: lines, type_code: type_code, currency_code: currency_code,
          allowance_charges: TypeCheck.check_all(:allowance_charges, allowance_charges, AllowanceCharge),
          prepaid_amount: Amount.coerce("BT-113", prepaid_amount, required: false),
          rounding_amount: Amount.coerce("BT-114", rounding_amount, required: false),
          vat_amounts: coerce_vat_amounts(vat_amounts),
          tax_currency_code: tax_currency_code,
          tax_amount_in_tax_currency: Amount.coerce("BT-111", tax_amount_in_tax_currency, required: false),
          invoicing_period: TypeCheck.check(:invoicing_period, invoicing_period, InvoicingPeriod, optional: true),
          due_date: due_date, delivery_date: delivery_date,
          deliver_to_address: TypeCheck.check(:deliver_to_address, deliver_to_address, DeliverToAddress,
            optional: true),
          payment_instructions: TypeCheck.check(:payment_instructions, payment_instructions, PaymentInstructions,
            optional: true),
          payment_terms: payment_terms,
          preceding_invoices: TypeCheck.check_all(:preceding_invoices, preceding_invoices, PrecedingInvoice),
          additional_documents: TypeCheck.check_all(:additional_documents, additional_documents, AdditionalDocument),
          target: target, profile_id: profile_id,
          notes: TypeCheck.check_all(:notes, notes, InvoiceNote), buyer_reference: buyer_reference,
          purchase_order_reference: purchase_order_reference, seller_order_reference: seller_order_reference,
          contract_reference: contract_reference, project_reference: project_reference,
          buyer_accounting_reference: buyer_accounting_reference
        )
        # Raises for the rules of the breakdown here, where the document is
        # created, not where it is first written
        vat_breakdown
        # What the syntax of the target has no place for, here and not only
        # when it is written
        self.target.limits.check(SyntaxAdapter.document(self))
      end

      # @return [String] BT-24 specification identifier, from the {#target}
      def customization_id
        target.specification_identifier
      end

      # The rules the document breaks that the validator of its target
      # reports but accepts. Empty in this proof of concept: the rules whose
      # level depends on the specification come with #112.
      #
      # @return [Array] the warnings
      def warnings
        []
      end

      # @return [BigDecimal] BT-106 = Σ BT-131 (BR-CO-10)
      def line_net_total
        lines.sum(BigDecimal(0), &:net_amount)
      end

      # @return [BigDecimal, nil] BT-107 = Σ BT-92 (BR-CO-11), +nil+ without allowances
      def allowance_total
        allowances = allowance_charges.reject(&:charge)
        allowances.sum(BigDecimal(0), &:amount) unless allowances.empty?
      end

      # @return [BigDecimal, nil] BT-108 = Σ BT-99 (BR-CO-12), +nil+ without charges
      def charge_total
        charges = allowance_charges.select(&:charge)
        charges.sum(BigDecimal(0), &:amount) unless charges.empty?
      end

      # @return [BigDecimal] BT-109 = BT-106 - BT-107 + BT-108 (BR-CO-13)
      def total_without_vat
        line_net_total - (allowance_total || 0) + (charge_total || 0)
      end

      # One entry per VAT category and rate, in the order the lines,
      # allowances and charges first name them (BR-CO-18, x-01). The taxable
      # amount is the sum of the line net amounts plus the charges minus the
      # allowances of the category and rate (x-08). The VAT amount is the one
      # given in +vat_amounts+, else the taxable amount times the rate.
      #
      # @return [Array<Model::TaxSubtotal>] BG-23
      def vat_breakdown
        groups = {}
        lines.each { |line| add_to_group(groups, line.vat_category, line.net_amount) }
        allowance_charges.each { |entry| add_to_group(groups, entry.vat_category, entry.signed_amount) }
        check_vat_amount_categories(groups.values.map { |group| group[:vat_category] })
        groups.values.map { |group| subtotal(group[:vat_category], group[:taxable_amount]) }
      end

      # @return [BigDecimal] BT-110 = Σ BT-117 (BR-CO-14)
      def vat_total
        vat_breakdown.sum(BigDecimal(0), &:tax_amount)
      end

      # @return [BigDecimal] BT-112 = BT-109 + BT-110 (BR-CO-15)
      def total_with_vat
        total_without_vat + vat_total
      end

      # @return [BigDecimal] BT-115 = BT-112 - BT-113 + BT-114 (BR-CO-16)
      def amount_due
        total_with_vat - (prepaid_amount || 0) + (rounding_amount || 0)
      end

      # The document in the syntax of its target, written from what it checked and derived,
      # without a {Model} in between: {SyntaxAdapter} hands it to the
      # serializer of the syntax, which writes it as it is.
      #
      # @example
      #   document.to_xml
      #
      # @return [String] UTF-8 encoded XML string in the syntax of the
      #   {#target}, decision 4 of #116
      def to_xml
        target.serializer.serialize(SyntaxAdapter.document(self))
      end

      # The visual PDF of the application with the XML embedded, as
      # ZUGFeRD or Factur-X with the profile of the {#target}, decision 5 of
      # #116: the profile is not named a second time, so XML and PDF cannot
      # state different things. zugpferd does not create the visual PDF.
      #
      # @example
      #   File.binwrite("invoice.pdf", document.to_pdf(File.binread("visual.pdf")))
      #
      # @param pdf [String, IO] the visual PDF
      # @param embedder [#embed] an embedder of {PDF} that returns the PDF,
      #   e.g. {PDF::IncrementalEmbedder}; default {PDF::InMemoryEmbedder}
      # @param options [Hash] further options of the embedder, e.g.
      #   +declare_pdfa:+ of {PDF::IncrementalEmbedder}
      # @return [String] the PDF/A-3, binary
      # @raise [ArgumentError] if the target is no PDF, e.g. XRechnung in UBL
      def to_pdf(pdf, embedder: nil, **options)
        raise ArgumentError, "the target #{target.name} is no PDF, use to_xml" unless target.pdf?

        require_relative "../pdf"
        embedder ||= PDF::InMemoryEmbedder.new
        embedder.embed(pdf: pdf, xml: to_xml, profile: target.pdf_profile, **options)
      end

      # The document as the writers write it, with the derived values. The
      # writers call it themselves, so a document is written as it is:
      # <tt>Zugpferd::UBL::Writer.new.write(document)</tt>. Not +to_model+,
      # which Rails gives a meaning of its own (ActiveModel::Conversion).
      #
      # @return [Model::BillingDocument] of the class for the type code, see
      #   {Model::DocumentTypes}
      def to_billing_document
        Model::DocumentTypes.class_for(type_code).new(
          number: number, issue_date: issue_date, type_code: type_code, currency_code: currency_code,
          tax_currency_code: tax_currency_code, due_date: due_date, delivery: delivery_model,
          customization_id: customization_id, profile_id: profile_id,
          notes: notes.map(&:to_invoice_note),
          buyer_reference: buyer_reference, purchase_order_reference: purchase_order_reference,
          seller_order_reference: seller_order_reference, contract_reference: contract_reference,
          project_reference: project_reference, buyer_accounting_reference: buyer_accounting_reference,
          seller: seller.to_seller, buyer: buyer.to_buyer,
          payment_instructions: payment_instructions&.to_payment_instructions, payment_terms: payment_terms,
          preceding_invoices: preceding_invoices.map(&:to_preceding_invoice),
          additional_documents: additional_documents.map(&:to_additional_document),
          line_items: lines.map(&:to_line_item),
          allowance_charges: allowance_charges.map(&:to_allowance_charge),
          tax_breakdown: tax_breakdown_model,
          monetary_totals: monetary_totals_model
        )
      end

      private

      # The delivery information (BG-13) of the model, with the invoicing
      # period (BG-14) and the deliver to address (BG-15); nil without any
      def delivery_model
        return nil unless delivery_date || invoicing_period || deliver_to_address

        Model::Delivery.new(
          actual_delivery_date: delivery_date,
          invoicing_period: invoicing_period &&
            Model::InvoicingPeriod.new(start_date: invoicing_period.start_date, end_date: invoicing_period.end_date),
          deliver_to_address: deliver_to_address&.to_deliver_to_address
        )
      end

      def coerce_vat_amounts(vat_amounts)
        unless vat_amounts.is_a?(Hash)
          raise ArgumentError, "vat_amounts must be a Hash, got #{InvalidValueError.shorten(vat_amounts.inspect)}"
        end

        vat_amounts.to_h do |vat_category, amount|
          [TypeCheck.check(:vat_amounts, vat_category, VatCategory), Amount.coerce("BT-117", amount)]
        end.freeze
      end

      def add_to_group(groups, vat_category, amount)
        key = [vat_category.code, vat_category.rate]
        group = groups[key] ||= {vat_category: vat_category, taxable_amount: BigDecimal(0)}
        unless group[:vat_category] == vat_category
          raise BusinessRuleError.new(["#{vat_category.rule_prefix}-01"], "BT-120/BT-121",
            "VAT category #{vat_category.code} has one exemption reason per rate, " \
            "as the VAT breakdown has one entry for it")
        end

        group[:taxable_amount] += amount
      end

      def check_vat_amount_categories(vat_categories)
        unknown = vat_amounts.keys.find { |vat_category| !vat_categories.include?(vat_category) }
        return unless unknown

        raise ArgumentError, "vat_amounts has VAT category #{describe(unknown)}, " \
                             "which no line, allowance or charge has"
      end

      # The rate of O is written as 0 in the breakdown: EN 16931 allows it
      # there (BR-48), XRechnung requires one (BR-DE-14)
      def subtotal(vat_category, taxable_amount)
        rate = vat_category.rate || BigDecimal(0)
        derived = (taxable_amount * rate / 100).round(Amount::DECIMALS, BigDecimal::ROUND_HALF_UP)
        Model::TaxSubtotal.new(
          taxable_amount: taxable_amount,
          tax_amount: vat_amount(vat_category, derived),
          category_code: vat_category.code, percent: rate,
          exemption_reason: vat_category.exemption_reason,
          exemption_reason_code: vat_category.exemption_reason_code
        )
      end

      # The given amount if it keeps BR-CO-17, else the derived one
      def vat_amount(vat_category, derived)
        given = vat_amounts[vat_category]
        return derived if given.nil?

        if vat_category.rate.nil? || vat_category.rate.zero?
          return given if given.zero?

          requirement = "the VAT amount of category #{describe(vat_category)} is 0"
        else
          return given if (given - derived).abs < VAT_AMOUNT_SLACK

          requirement = "the VAT amount of category #{describe(vat_category)} lies less than " \
                        "#{VAT_AMOUNT_SLACK.to_s("F")} from the taxable amount times the rate, " \
                        "#{derived.to_s("F")}"
        end
        raise BusinessRuleError.new(["BR-CO-17"], "BT-117", requirement, given.to_s("F"))
      end

      def describe(vat_category)
        return vat_category.code if vat_category.rate.nil?

        "#{vat_category.code} at #{vat_category.rate.to_s("F").delete_suffix(".0")} %"
      end

      def tax_breakdown_model
        breakdown = Model::TaxBreakdown.new(tax_amount: vat_total,
          tax_amount_in_tax_currency: tax_amount_in_tax_currency)
        breakdown.subtotals = vat_breakdown
        breakdown
      end

      def monetary_totals_model
        Model::MonetaryTotals.new(
          line_extension_amount: line_net_total, tax_exclusive_amount: total_without_vat,
          tax_inclusive_amount: total_with_vat, payable_amount: amount_due,
          allowance_total_amount: allowance_total, charge_total_amount: charge_total,
          prepaid_amount: prepaid_amount, payable_rounding_amount: rounding_amount
        )
      end
    end
  end
end
