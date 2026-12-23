module Zugpferd
  module PDF
    module Incremental
      # Checks the annotation flags PDF/A requires: {Checks::ANNOTATIONS}.
      # A flag is a bit, so this is checked exactly; nothing is repaired.
      class AnnotationFlags
        CHECK = Checks::ANNOTATIONS

        PRINT = 4
        NOT_ALLOWED = 1 | 2 | 32 | 256 # Invisible, Hidden, NoView, ToggleNoView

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
              next if subtype == :Popup || allowed?(@source.resolve(annotation[:F]))

              CHECK.problem("page #{index + 1}", "#{subtype} annotation needs /F with the Print flag set and " \
                "Invisible, Hidden, NoView and ToggleNoView not set (in Prawn: link_annotation(..., F: 4))")
            end
          end
        end

        private

        def allowed?(flags)
          flags.is_a?(Integer) && flags.anybits?(PRINT) && flags.nobits?(NOT_ALLOWED)
        end
      end
    end
  end
end
