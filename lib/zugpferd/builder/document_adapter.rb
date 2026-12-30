require_relative "../document"

module Zugpferd
  module Builder
    # Hands an outgoing document to the serializers, without a {Model} in
    # between: what {Builder} checked and derived is written as it is.
    #
    # Its business terms have one place each here. Where EN 16931 has a
    # term that {Builder} does not hold, e.g. the VAT point date (BT-7),
    # it is nil, so that the serializers write nothing for it.
    module DocumentAdapter
      # @param document [BillingDocument]
      # @return [Document]
      def self.document(document)
        Document.new(
          customization_id: document.customization_id, profile_id: document.profile_id,
          number: document.number, issue_date: document.issue_date, type_code: document.type_code,
          currency_code: document.currency_code, tax_currency_code: document.tax_currency_code,
          due_date: document.due_date, tax_point_date: nil, tax_point_date_code: nil,
          notes: document.notes.map { |note| Document::Note.new(content: note.content, subject_code: note.subject_code) },
          buyer_reference: document.buyer_reference, buyer_accounting_reference: document.buyer_accounting_reference,
          purchase_order_reference: document.purchase_order_reference,
          seller_order_reference: document.seller_order_reference, contract_reference: document.contract_reference,
          project_reference: document.project_reference, tender_or_lot_reference: nil,
          despatch_advice_reference: nil, receiving_advice_reference: nil, invoiced_object_identifier: nil,
          preceding_invoices: document.preceding_invoices.map do |preceding|
            Document::PrecedingInvoice.new(number: preceding.number, issue_date: preceding.issue_date)
          end,
          additional_documents: document.additional_documents.map { |additional| additional_document(additional) },
          seller: seller(document.seller), buyer: buyer(document.buyer), payee: nil, seller_tax_representative: nil,
          delivery: delivery(document),
          payment_instructions: payment_instructions(document.payment_instructions),
          payment_terms: document.payment_terms,
          allowance_charges: document.allowance_charges.map { |allowance_charge| allowance_charge(allowance_charge) },
          tax_breakdown: tax_breakdown(document), monetary_totals: monetary_totals(document),
          line_items: document.lines.map { |line| line_item(line) }
        )
      end

      def self.identifier(identifier)
        return nil unless identifier

        Document::Identifier.new(value: identifier.value, scheme: identifier.scheme, scheme_version: nil)
      end

      # BT-30 and BT-47 are a String in Builder, written without a scheme
      def self.legal_registration_id(value)
        return nil unless value

        Document::Identifier.new(value: value, scheme: nil, scheme_version: nil)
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
        Document::Seller.new(
          name: seller.name, trading_name: seller.trading_name,
          identifiers: seller.identifiers.map { |seller_identifier| identifier(seller_identifier) },
          legal_registration_id: legal_registration_id(seller.legal_registration_id),
          vat_identifier: seller.vat_identifier, tax_registration_identifier: seller.tax_registration_identifier,
          legal_form: seller.legal_form, electronic_address: identifier(seller.electronic_address),
          postal_address: address(seller.postal_address), contact: contact(seller.contact)
        )
      end

      def self.buyer(buyer)
        Document::Buyer.new(
          name: buyer.name, trading_name: buyer.trading_name, identifier: identifier(buyer.identifier),
          legal_registration_id: legal_registration_id(buyer.legal_registration_id),
          vat_identifier: buyer.vat_identifier, electronic_address: identifier(buyer.electronic_address),
          postal_address: address(buyer.postal_address), contact: contact(buyer.contact)
        )
      end

      # BG-13 from the actual delivery date (BT-72), the invoicing period
      # (BG-14) and the deliver to address (BG-15), if there is any of them
      def self.delivery(document)
        return nil unless document.delivery_date || document.invoicing_period || document.deliver_to_address

        period = document.invoicing_period
        Document::Delivery.new(
          actual_delivery_date: document.delivery_date, location_identifier: nil, party_name: nil,
          deliver_to_address: address(document.deliver_to_address),
          invoicing_period: period && Document::Period.new(start_date: period.start_date, end_date: period.end_date)
        )
      end

      def self.additional_document(additional)
        Document::AdditionalDocument.new(id: additional.id, description: additional.description,
          external_uri: additional.external_uri, content: additional.content, mime_code: additional.mime_code,
          filename: additional.filename)
      end

      # One credit transfer (BG-17) with the account, a card (BG-18) with
      # its number, a direct debit (BG-19) with any of its values
      def self.payment_instructions(payment)
        return nil unless payment

        credit_transfers = if payment.account_id
          [Document::CreditTransfer.new(account_id: payment.account_id, account_name: payment.account_name,
            payment_service_provider_id: payment.payment_service_provider_id)]
        else
          []
        end
        card = if payment.card_account_id
          Document::PaymentCard.new(account_id: payment.card_account_id, holder_name: payment.card_holder_name,
            network_id: payment.card_network_id)
        end
        debit = if payment.mandate_reference || payment.creditor_reference_id || payment.debited_account_id
          Document::DirectDebit.new(mandate_reference: payment.mandate_reference,
            creditor_reference_id: payment.creditor_reference_id, debited_account_id: payment.debited_account_id)
        end
        Document::PaymentInstructions.new(payment_means_code: payment.payment_means_code, payment_means_text: nil,
          payment_id: payment.payment_id, credit_transfers: credit_transfers, payment_card: card, direct_debit: debit)
      end

      def self.allowance_charge(allowance_charge)
        Document::AllowanceCharge.new(
          charge_indicator: allowance_charge.charge, amount: allowance_charge.amount,
          base_amount: allowance_charge.base_amount, multiplier_factor: allowance_charge.percentage,
          reason: allowance_charge.reason, reason_code: allowance_charge.reason_code,
          tax_category_code: allowance_charge.vat_category.code, tax_percent: allowance_charge.vat_category.rate,
          currency_code: nil
        )
      end

      # The derived VAT breakdown (BG-23) and VAT totals (BT-110, BT-111)
      def self.tax_breakdown(document)
        Document::TaxBreakdown.new(
          tax_amount: document.vat_total, tax_amount_in_tax_currency: document.tax_amount_in_tax_currency,
          currency_code: nil,
          subtotals: document.vat_breakdown.map do |subtotal|
            Document::TaxSubtotal.new(
              taxable_amount: subtotal.taxable_amount, tax_amount: subtotal.tax_amount,
              category_code: subtotal.category_code, percent: subtotal.percent,
              exemption_reason: subtotal.exemption_reason, exemption_reason_code: subtotal.exemption_reason_code,
              currency_code: nil
            )
          end
        )
      end

      # The derived totals (BG-22)
      def self.monetary_totals(document)
        Document::MonetaryTotals.new(
          line_extension_amount: document.line_net_total, allowance_total_amount: document.allowance_total,
          charge_total_amount: document.charge_total, tax_exclusive_amount: document.total_without_vat,
          tax_inclusive_amount: document.total_with_vat, prepaid_amount: document.prepaid_amount,
          payable_rounding_amount: document.rounding_amount, payable_amount: document.amount_due
        )
      end

      # The unit of the price base quantity (BT-150) is the unit of the
      # line (BT-130), see {Line}
      def self.line_item(line)
        period = line.period
        Document::LineItem.new(
          id: line.id, note: line.note, invoiced_quantity: line.quantity, unit_code: line.unit_code,
          line_extension_amount: line.net_amount, buyer_accounting_reference: nil,
          period_start_date: period&.start_date, period_end_date: period&.end_date,
          purchase_order_line_reference: nil, object_identifier: line.object_identifier,
          object_identifier_scheme: line.object_identifier_scheme,
          allowance_charges: line.allowance_charges.map do |allowance_charge|
            Document::LineAllowanceCharge.new(
              charge_indicator: allowance_charge.charge, amount: allowance_charge.amount,
              base_amount: allowance_charge.base_amount, multiplier_factor: allowance_charge.percentage,
              reason: allowance_charge.reason, reason_code: allowance_charge.reason_code
            )
          end,
          item: Document::Item.new(
            name: line.item_name, description: line.item_description, sellers_identifier: line.sellers_item_identifier,
            buyers_identifier: nil, standard_identifier: nil, classifications: [], origin_country_code: nil,
            tax_category: line.vat_category.code, tax_percent: line.vat_category.rate, item_attributes: []
          ),
          price: Document::Price.new(
            amount: line.net_price, base_quantity: line.price_base_quantity,
            base_quantity_unit_code: (line.unit_code if line.price_base_quantity), discount_amount: nil,
            gross_amount: nil
          )
        )
      end

      private_class_method :identifier, :legal_registration_id, :address, :contact, :seller, :buyer, :delivery,
        :additional_document, :payment_instructions, :allowance_charge, :tax_breakdown, :monetary_totals, :line_item
    end
  end
end
