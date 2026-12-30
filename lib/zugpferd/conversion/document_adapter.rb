require_relative "../document"

module Zugpferd
  module Conversion
    # Hands a document a reader returned to the serializers, as it is.
    #
    # It decides nothing: a code outside its list or an amount of 10.005 is
    # passed on unchanged, as a converter does not change the content of
    # someone else's invoice. What the validator of the target would reject
    # is the converter's to report, not the adapter's.
    module DocumentAdapter
      # @param document [Model::BillingDocument]
      # @return [Document]
      def self.document(document)
        Document.new(
          customization_id: document.customization_id, profile_id: document.profile_id,
          number: document.number, issue_date: document.issue_date, type_code: document.type_code,
          currency_code: document.currency_code, tax_currency_code: document.tax_currency_code,
          due_date: document.due_date, tax_point_date: document.tax_point_date,
          tax_point_date_code: document.tax_point_date_code,
          notes: document.notes.map { |note| Document::Note.new(content: note.content, subject_code: note.subject_code) },
          buyer_reference: document.buyer_reference, buyer_accounting_reference: document.buyer_accounting_reference,
          purchase_order_reference: document.purchase_order_reference,
          seller_order_reference: document.seller_order_reference, contract_reference: document.contract_reference,
          project_reference: document.project_reference, tender_or_lot_reference: document.tender_or_lot_reference,
          despatch_advice_reference: document.despatch_advice_reference,
          receiving_advice_reference: document.receiving_advice_reference,
          invoiced_object_identifier: identifier(document.invoiced_object_identifier),
          preceding_invoices: document.preceding_invoices.map do |preceding|
            Document::PrecedingInvoice.new(number: preceding.number, issue_date: preceding.issue_date)
          end,
          additional_documents: document.additional_documents.map { |additional| additional_document(additional) },
          seller: seller(document.seller), buyer: buyer(document.buyer), payee: payee(document.payee),
          seller_tax_representative: seller_tax_representative(document.seller_tax_representative),
          delivery: delivery(document.delivery),
          payment_instructions: payment_instructions(document.payment_instructions),
          payment_terms: document.payment_terms,
          allowance_charges: document.allowance_charges.map { |allowance_charge| allowance_charge(allowance_charge) },
          tax_breakdown: tax_breakdown(document.tax_breakdown),
          monetary_totals: monetary_totals(document.monetary_totals),
          line_items: document.line_items.map { |line| line_item(line) }
        )
      end

      def self.identifier(identifier)
        return nil unless identifier

        Document::Identifier.new(value: identifier.value, scheme: identifier.scheme,
          scheme_version: identifier.scheme_version)
      end

      def self.address(address)
        return nil unless address

        Document::Address.new(street_name: address.street_name, additional_street_name: address.additional_street_name,
          address_line_3: address.address_line_3, city_name: address.city_name, postal_zone: address.postal_zone,
          country_subdivision: address.country_subdivision, country_code: address.country_code)
      end

      def self.contact(contact)
        return nil unless contact

        Document::Contact.new(name: contact.name, telephone: contact.telephone, email: contact.email)
      end

      def self.seller(seller)
        return nil unless seller

        Document::Seller.new(
          name: seller.name, trading_name: seller.trading_name,
          identifiers: seller.identifiers.map { |seller_identifier| identifier(seller_identifier) },
          legal_registration_id: identifier(seller.legal_registration_id), vat_identifier: seller.vat_identifier,
          tax_registration_identifier: seller.tax_registration_identifier, legal_form: seller.legal_form,
          electronic_address: identifier(seller.electronic_address), postal_address: address(seller.postal_address),
          contact: contact(seller.contact)
        )
      end

      def self.buyer(buyer)
        return nil unless buyer

        Document::Buyer.new(
          name: buyer.name, trading_name: buyer.trading_name, identifier: identifier(buyer.identifier),
          legal_registration_id: identifier(buyer.legal_registration_id), vat_identifier: buyer.vat_identifier,
          electronic_address: identifier(buyer.electronic_address), postal_address: address(buyer.postal_address),
          contact: contact(buyer.contact)
        )
      end

      def self.payee(payee)
        return nil unless payee

        Document::Payee.new(name: payee.name, identifier: identifier(payee.identifier),
          legal_registration_id: identifier(payee.legal_registration_id))
      end

      def self.seller_tax_representative(representative)
        return nil unless representative

        Document::SellerTaxRepresentative.new(name: representative.name, vat_identifier: representative.vat_identifier,
          postal_address: address(representative.postal_address))
      end

      def self.delivery(delivery)
        return nil unless delivery

        period = delivery.invoicing_period
        Document::Delivery.new(
          actual_delivery_date: delivery.actual_delivery_date,
          location_identifier: identifier(delivery.location_identifier), party_name: delivery.party_name,
          deliver_to_address: address(delivery.deliver_to_address),
          invoicing_period: period && Document::Period.new(start_date: period.start_date, end_date: period.end_date)
        )
      end

      def self.additional_document(additional)
        Document::AdditionalDocument.new(id: additional.id, description: additional.description,
          external_uri: additional.external_uri, content: additional.content, mime_code: additional.mime_code,
          filename: additional.filename)
      end

      def self.payment_instructions(payment)
        return nil unless payment

        card = payment.payment_card
        debit = payment.direct_debit
        Document::PaymentInstructions.new(
          payment_means_code: payment.payment_means_code, payment_means_text: payment.payment_means_text,
          payment_id: payment.payment_id,
          credit_transfers: payment.credit_transfers.map do |transfer|
            Document::CreditTransfer.new(account_id: transfer.account_id, account_name: transfer.account_name,
              payment_service_provider_id: transfer.payment_service_provider_id)
          end,
          payment_card: card && Document::PaymentCard.new(account_id: card.account_id, holder_name: card.holder_name,
            network_id: card.network_id),
          direct_debit: debit && Document::DirectDebit.new(mandate_reference: debit.mandate_reference,
            creditor_reference_id: debit.creditor_reference_id, debited_account_id: debit.debited_account_id)
        )
      end

      def self.allowance_charge(allowance_charge)
        Document::AllowanceCharge.new(
          charge_indicator: allowance_charge.charge_indicator, amount: allowance_charge.amount,
          base_amount: allowance_charge.base_amount, multiplier_factor: allowance_charge.multiplier_factor,
          reason: allowance_charge.reason, reason_code: allowance_charge.reason_code,
          tax_category_code: allowance_charge.tax_category_code, tax_percent: allowance_charge.tax_percent,
          currency_code: allowance_charge.currency_code
        )
      end

      def self.tax_breakdown(breakdown)
        return nil unless breakdown

        Document::TaxBreakdown.new(
          tax_amount: breakdown.tax_amount, tax_amount_in_tax_currency: breakdown.tax_amount_in_tax_currency,
          currency_code: breakdown.currency_code,
          subtotals: breakdown.subtotals.map do |subtotal|
            Document::TaxSubtotal.new(
              taxable_amount: subtotal.taxable_amount, tax_amount: subtotal.tax_amount,
              category_code: subtotal.category_code, percent: subtotal.percent,
              exemption_reason: subtotal.exemption_reason, exemption_reason_code: subtotal.exemption_reason_code,
              currency_code: subtotal.currency_code
            )
          end
        )
      end

      def self.monetary_totals(totals)
        return nil unless totals

        Document::MonetaryTotals.new(
          line_extension_amount: totals.line_extension_amount, allowance_total_amount: totals.allowance_total_amount,
          charge_total_amount: totals.charge_total_amount, tax_exclusive_amount: totals.tax_exclusive_amount,
          tax_inclusive_amount: totals.tax_inclusive_amount, prepaid_amount: totals.prepaid_amount,
          payable_rounding_amount: totals.payable_rounding_amount, payable_amount: totals.payable_amount
        )
      end

      def self.line_item(line)
        Document::LineItem.new(
          id: line.id, note: line.note, invoiced_quantity: line.invoiced_quantity, unit_code: line.unit_code,
          line_extension_amount: line.line_extension_amount, buyer_accounting_reference: line.buyer_accounting_reference,
          period_start_date: line.period_start_date, period_end_date: line.period_end_date,
          purchase_order_line_reference: line.purchase_order_line_reference,
          object_identifier: line.object_identifier, object_identifier_scheme: line.object_identifier_scheme,
          allowance_charges: line.allowance_charges.map do |allowance_charge|
            Document::LineAllowanceCharge.new(
              charge_indicator: allowance_charge.charge_indicator, amount: allowance_charge.amount,
              base_amount: allowance_charge.base_amount, multiplier_factor: allowance_charge.multiplier_factor,
              reason: allowance_charge.reason, reason_code: allowance_charge.reason_code
            )
          end,
          item: item(line.item), price: price(line.price)
        )
      end

      def self.item(item)
        return nil unless item

        Document::Item.new(
          name: item.name, description: item.description, sellers_identifier: item.sellers_identifier,
          buyers_identifier: item.buyers_identifier, standard_identifier: identifier(item.standard_identifier),
          classifications: item.classifications.map { |classification| identifier(classification) },
          origin_country_code: item.origin_country_code, tax_category: item.tax_category,
          tax_percent: item.tax_percent,
          item_attributes: item.item_attributes.map do |attribute|
            Document::ItemAttribute.new(name: attribute.name, value: attribute.value)
          end
        )
      end

      def self.price(price)
        return nil unless price

        Document::Price.new(amount: price.amount, base_quantity: price.base_quantity,
          base_quantity_unit_code: price.base_quantity_unit_code, discount_amount: price.discount_amount,
          gross_amount: price.gross_amount)
      end

      private_class_method :identifier, :address, :contact, :seller, :buyer, :payee, :seller_tax_representative,
        :delivery, :additional_document, :payment_instructions, :allowance_charge, :tax_breakdown,
        :monetary_totals, :line_item, :item, :price
    end
  end
end
