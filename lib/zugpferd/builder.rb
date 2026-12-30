require_relative "builder/billing_document"
require_relative "builder/billing_document_builder"
require_relative "builder/document_adapter"

module Zugpferd
  # Builds an invoice or credit note from the caller's data, the
  # counterpart of the readers: a reader takes what someone else wrote and
  # checks no rule, the builder takes the caller's own data and checks it
  # where it is given. {.build} is the way in; the values it is built from
  # are classes of this module.
  #
  # It catches what follows from the data at hand. It does not replace the
  # Schematron: the validator of the target decides whether an invoice is
  # valid.
  module Builder
    # What {Builder.build} returns: the document and its warnings.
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

    # Builds a document in nested blocks, in the structure of the invoice:
    # the parties with their addresses, the lines with their allowances
    # and charges. Each value is checked where it is given, as with
    # {BillingDocument.new}; see {BillingDocumentBuilder}.
    #
    # @example
    #   document = Zugpferd::Builder.build(number: "RE-1", issue_date: Date.today) do |invoice|
    #     invoice.seller(name: "Seller GmbH", vat_identifier: "DE123456789") do |seller|
    #       seller.postal_address(country_code: "DE", city_name: "Berlin", postal_zone: "10115")
    #     end
    #     invoice.buyer(name: "Buyer AG") do |buyer|
    #       buyer.postal_address(country_code: "DE", city_name: "Munich", postal_zone: "80331")
    #     end
    #     standard = Zugpferd::Builder::VatCategory.standard(19)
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
    # step. {BillingDocument.new} returns the document alone.
    #
    # @example
    #   document, warnings = Zugpferd::Builder.build(target: :xrechnung_3_0_ubl, ...) do |invoice|
    #     # ...
    #   end
    #
    # @param attributes [Hash] attributes of {BillingDocument.new} that are no collection
    # @yieldparam invoice [BillingDocumentBuilder]
    # @return [Built] the document and its warnings, which destructures
    #   as +document, warnings = ...+
    # @raise [BusinessRuleError] where a value breaks a rule, and as
    #   {BillingDocument.new}
    # @raise [UnwritableValueError] where a value has no place in the
    #   syntax of the target, e.g. a second preceding invoice in CII
    def self.build(**attributes)
      builder = BillingDocumentBuilder.new(**attributes)
      yield builder if block_given?
      document = builder.to_document
      Built.new(document: document, warnings: document.warnings)
    end
  end
end
