module Zugpferd
  module PDF
    module Incremental
      # One rule IncrementalEmbedder checks: what it checks, how far, and
      # the clause of ISO 19005-3 (PDF/A-3) it comes from. Every check
      # answers yes or no from the PDF's structure; none guesses.
      #
      # @!attribute [r] clause
      #   @return [String, nil] e.g. "6.2.11.4.1"; nil for a check that
      #     keeps the output consistent but that no clause veraPDF tests
      #     asks for
      # @!attribute [r] rule
      #   @return [String] what is checked
      # @!attribute [r] scope
      #   @return [String] how far the check reaches, and what it leaves out
      # @!attribute [r] applies
      #   @return [Symbol] :always, or :declare_pdfa for a PDF the caller vouches for
      Check = Data.define(:clause, :rule, :scope, :applies) do
        # @param location [String] e.g. "page 1" or "object 12"
        # @return [String] the message for a PDF that breaks the rule,
        #   ending with the clause
        def problem(location, text)
          message = "#{location}: #{text}"
          clause ? "#{message} (ISO 19005-3, #{clause})" : message
        end
      end

      # Every check IncrementalEmbedder runs, and what it does not check.
      # The guide's table follows this list; a test keeps the two in step.
      module Checks
        HEADER = Check.new(
          clause: "6.1.2",
          rule: "the file header is %PDF-1.n",
          scope: "the first bytes of the file",
          applies: :always
        )

        ENCRYPTION = Check.new(
          clause: "6.1.3",
          rule: "the PDF is not encrypted",
          scope: "the newest trailer",
          applies: :always
        )

        ATTACHMENTS = Check.new(
          clause: "6.8",
          rule: "every embedded file has a file specification with /F, /UF and /AFRelationship, " \
                "a MIME type (/Subtype), and is listed in an /AF array",
          scope: "every file specification in the file, written inline or as an object of its own",
          applies: :always
        )

        FONTS = Check.new(
          clause: "6.2.11.4.1",
          rule: "every font has an embedded font program",
          scope: "every font in the file, used or not, so it may reject a valid PDF; PDF/A asks only for the " \
                 "fonts used. Type 3 fonts need no program. It does not check that the program has every " \
                 "glyph the text uses",
          applies: :declare_pdfa
        )

        ANNOTATIONS = Check.new(
          clause: "6.3.2",
          rule: "every annotation but a Popup has /F with the Print flag set and Invisible, Hidden, NoView " \
                "and ToggleNoView not set",
          scope: "the annotations in each page's /Annots",
          applies: :declare_pdfa
        )

        ACTIONS = Check.new(
          clause: "6.5.1",
          rule: "no action of a type PDF/A forbids, such as Launch or JavaScript",
          scope: "every dictionary in the file whose /S names such a type and whose /Type, if any, is " \
                 "/Action; used or not",
          applies: :declare_pdfa
        )

        INTERPOLATE = Check.new(
          clause: "6.2.8",
          rule: "no image XObject has /Interpolate true",
          scope: "image XObjects; inline images inside content streams are not read",
          applies: :declare_pdfa
        )

        OUTPUT_INTENT = Check.new(
          clause: "6.2.3",
          rule: "the PDF has no output intent, or a PDF/A one (/S /GTS_PDFA1)",
          scope: "the catalog's /OutputIntents. Without one, the embedder adds the sRGB intent. Next to " \
                 "another kind, e.g. a PDF/X intent, it adds none, since PDF/A requires all output intents " \
                 "to share one profile",
          applies: :declare_pdfa
        )

        INFO_DATES = Check.new(
          clause: nil,
          rule: "/CreationDate and /ModDate in the Info dictionary are PDF dates",
          scope: "the Info dictionary. The XMP metadata written repeats its dates and cannot repeat one " \
                 "that is no date. veraPDF does not test this for PDF/A-3",
          applies: :declare_pdfa
        )

        ALL = [HEADER, ENCRYPTION, ATTACHMENTS, FONTS, ANNOTATIONS, ACTIONS, INTERPOLATE, OUTPUT_INTENT,
               INFO_DATES].freeze

        # What a PDF the caller vouches for may still get wrong: these
        # would need the content streams read, so they are not checked.
        #
        # Checks that could be added, left out to keep this embedder small.
        # Each answers yes or no; none would need a guess:
        #
        # - from the PDF's structure, like the checks above: an /AP
        #   appearance stream on every annotation but a Popup or Link
        #   (6.3.3); no DeviceCMYK image, shading or colour space next to
        #   the sRGB intent (6.2.4.3); actions against PDF/A's allow-list
        #   instead of a list of forbidden types, which lets SetState, NOP
        #   and unknown types through (6.5.1), and Named actions only
        #   NextPage, PrevPage, FirstPage and LastPage; no /AA on the
        #   catalog or the pages (6.5.2); no NeedAppearances true or XFA in
        #   the AcroForm (6.4.1, 6.4.2)
        # - from the content streams, which pdf-reader can walk operator by
        #   operator, form XObjects and appearance streams included: no
        #   CMYK colour operators (k, K, or cs with DeviceCMYK) next to the
        #   sRGB intent (6.2.4.3); no glyph 0, the .notdef glyph, in a Type 0
        #   font with Identity-H (6.2.11.8)
        # - a PDF certified with DocMDP (/Perms /DocMDP): the update breaks
        #   the certification, so it could raise instead of embedding
        NOT_CHECKED = [
          "every character shown has a glyph in its font",
          "the colours suit the sRGB output intent (ISO 19005-3, 6.2.4.3)",
          "every annotation but a Popup or Link has an appearance stream (ISO 19005-3, 6.3.3)",
          "transparency and blend modes",
          "inline images",
          "the font dictionaries agree with their font programs, e.g. glyph widths",
          "every other rule of ISO 19005-3",
        ].freeze
      end
    end
  end
end
