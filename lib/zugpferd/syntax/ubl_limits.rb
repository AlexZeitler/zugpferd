require_relative "document"
require_relative "../ubl/mapping"
require_relative "../payment_account_check"
require_relative "../model/document_types"

module Zugpferd
  module Syntax
    module UBL
      # What UBL has no place for, as a fact of the syntax: the serializer
      # refuses it, and {Builder} refuses it for a UBL target where the
      # document is built, before anything is written.
      class Limits
        include Zugpferd::UBL::Mapping
        include PaymentAccountCheck

        # @param document [Syntax::Document]
        # @return [void]
        # @raise [UnwritableValueError] if a credit note has a due date (BT-9) but
        #   no payment instructions (BG-16), if the payment account name (BT-85) or the
        #   payment service provider identifier (BT-86) comes without the account (BT-84), if
        #   the payment card holder name (BT-88) comes without the card number (BT-87), or if
        #   a seller identifier (BT-29) or the payee identifier (BT-60) has the scheme SEPA
        def check(document)
          check_due_date(document)
          check_payment_account(document.payment_instructions, SyntaxBinding::UBL_2_1)
          check_payment_card(document.payment_instructions, SyntaxBinding::UBL_2_1)
          check_party_identifiers(document)
        end

        private

        # A credit note has no cbc:DueDate, see {#build_payment_means}
        def check_due_date(doc)
          return unless Model::DocumentTypes.credit_note?(doc.type_code) && doc.due_date && doc.payment_instructions.nil?

          raise UnwritableValueError.new("BT-9", syntax: SyntaxBinding::UBL_2_1,
            limit: "a credit note has a place for the due date only in the payment instructions (BG-16), " \
                   "and the document has none",
            ways_out: ["add payment instructions (BG-16) with a payment means code (BT-81)", "write CII"])
        end

        # A seller identifier (BT-29) or payee identifier (BT-60) with the
        # scheme SEPA would be read as the creditor identifier (BT-90), which
        # UBL writes at the same place
        def check_party_identifiers(doc)
          identifiers = {"BT-29" => doc.seller&.identifiers || [], "BT-60" => [doc.payee&.identifier].compact}
          business_term, = identifiers.find do |_term, list|
            list.any? { |identifier| identifier.scheme == CREDITOR_REFERENCE_SCHEME }
          end
          return unless business_term

          party = (business_term == "BT-29") ? "seller" : "payee"
          raise UnwritableValueError.new(business_term, syntax: SyntaxBinding::UBL_2_1,
            limit: "UBL writes a #{party} identifier with the scheme #{CREDITOR_REFERENCE_SCHEME} where it writes " \
                   "the bank assigned creditor identifier (BT-90), and a recipient would read it as such",
            ways_out: ["set the creditor identifier as creditor_reference_id of the direct debit (BG-19)",
              "write CII"])
        end
      end
    end
  end
end
