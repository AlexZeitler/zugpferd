module Zugpferd
  module Model
    # Maps the invoice type code (BT-3) to a model class, for the readers of
    # both syntaxes and the UBL writer.
    module DocumentTypes
      # Type codes of credit notes (UNTDID 1001) that EN 16931 allows; in UBL
      # the codes of cbc:CreditNoteTypeCode. XRechnung recommends 381 only
      # (BR-DE-17, a warning), ZUGFeRD allows all of them.
      CREDIT_NOTE_CODES = %w[81 83 261 262 296 308 381 396 420 458 532].freeze

      # Model class per type code. Codes not listed are read as {Invoice}.
      CLASSES = CREDIT_NOTE_CODES.to_h { |code| [code, CreditNote] }.merge(
        "384" => CorrectedInvoice,
        "389" => SelfBilledInvoice,
        "326" => PartialInvoice,
        "386" => PrepaymentInvoice,
      ).freeze

      # @param type_code [String, #to_s, nil] BT-3; +to_s+ so that an Integer
      #   such as 381 maps like "381" instead of raising
      # @return [Class] the model class, {Invoice} for unknown codes and nil
      def self.class_for(type_code)
        CLASSES.fetch(type_code.to_s.strip, Invoice)
      end

      # @param type_code [String, #to_s, nil] BT-3
      # @return [Boolean] whether the code denotes a credit note
      def self.credit_note?(type_code)
        CREDIT_NOTE_CODES.include?(type_code.to_s.strip)
      end
    end
  end
end
