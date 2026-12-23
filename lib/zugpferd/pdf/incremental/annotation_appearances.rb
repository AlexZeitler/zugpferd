module Zugpferd
  module PDF
    module Incremental
      # Checks that annotations have the appearance stream PDF/A requires:
      # {Checks::APPEARANCES}. Whether /AP is there is read off the
      # annotation, so this is checked exactly; nothing is repaired.
      class AnnotationAppearances
        CHECK = Checks::APPEARANCES

        # A Popup is drawn by its parent, a Link draws nothing of its own.
        EXEMPT = %i[Popup Link].freeze

        # @param source [Source]
        def initialize(source)
          @source = source
        end

        # @return [Array<String>] one message per annotation that breaks the rule
        def problems
          @source.page_references.each_with_index.flat_map do |page, index|
            @source.array(@source.dictionary(page)[:Annots]).filter_map do |reference|
              annotation = @source.dictionary(reference)
              subtype = @source.resolve(annotation[:Subtype])
              next if EXEMPT.include?(subtype) || annotation.key?(:AP) || without_area?(annotation)

              CHECK.problem("page #{index + 1}", "#{subtype} annotation has no appearance stream (/AP) " \
                "(in Prawn: text_annotation writes none)")
            end
          end
        end

        private

        # An annotation whose /Rect has neither width nor height needs no
        # appearance (ISO 19005-3, 6.3.3).
        def without_area?(annotation)
          left, bottom, right, top = @source.array(annotation[:Rect]).map { |value| @source.resolve(value) }
          return false unless [left, bottom, right, top].all?(Numeric)

          left == right && bottom == top
        end
      end
    end
  end
end
