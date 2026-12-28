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

        APPEARANCES = Check.new(
          clause: "6.3.3",
          rule: "every annotation but a Popup or Link has an appearance stream (/AP)",
          scope: "the annotations in each page's /Annots; one whose /Rect has neither width nor height needs none",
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

        DEVICE_CMYK = Check.new(
          clause: "6.2.4.3",
          rule: "nothing is painted in DeviceCMYK unless the output intent is CMYK",
          scope: "what each page paints, the form XObjects it paints included, and the annotations' appearance " \
                 "streams: the k and K operators, colour spaces set with cs and CS, images, inline images and " \
                 "shadings; an Indexed colour space counts by its base. Not read: patterns, Type 3 glyphs, soft " \
                 "masks, and the alternate space of Separation and DeviceN. A DefaultCMYK colour space anywhere " \
                 "in the file turns the check off",
          applies: :declare_pdfa
        )

        NOTDEF = Check.new(
          clause: "6.2.11.8",
          rule: "no text shows the .notdef glyph",
          scope: "text in the same content streams, in a Type 0 font with Identity-H or Identity-V encoding, as " \
                 "Chrome writes it: its glyph is found through /CIDToGIDMap. Text in other fonts is not checked",
          applies: :declare_pdfa
        )

        GLYPHS = Check.new(
          clause: "6.2.11.4.1",
          rule: "every character shown has a glyph in its embedded font program",
          scope: "text in the same content streams, in a symbolic TrueType font without /Encoding, as Prawn " \
                 "writes it: a code the font program's (3,0) or (1,0) cmap maps to no glyph. Text in other fonts " \
                 "is not checked",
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

        ALL = [HEADER, ENCRYPTION, ATTACHMENTS, FONTS, ANNOTATIONS, APPEARANCES, ACTIONS, INTERPOLATE, OUTPUT_INTENT,
               INFO_DATES, DEVICE_CMYK, NOTDEF, GLYPHS].freeze

        # What a PDF the caller vouches for may still get wrong: these are
        # not checked.
        #
        # Checks that could be added exactly, left out because the producers
        # this embedder is for (Chrome, Prawn) do not write what they look
        # for. Each names its veraPDF rule:
        #
        # - in the AcroForm: no NeedAppearances true (6.4.1-3) or XFA
        #   (6.4.2-1); no /A or /AA on widgets and fields (6.4.1-1, -2)
        # - no /AA on the catalog or the pages (6.5.2-1, -2); Named actions
        #   only NextPage, PrevPage, FirstPage, LastPage (6.5.1-2)
        # - ExtGState: no /TR, no /TR2 but /Default, no /HTP (6.2.5-1 to -3);
        #   blend modes of ISO 32000-1 only (6.2.10-1)
        # - streams: no /F, /FFilter or /FDecodeParms (6.1.7.1-3); no
        #   LZWDecode, Crypt only as Identity (6.1.7.2-1)
        # - XObjects: no /Alternates or /OPI on images (6.2.8-1, -2), no
        #   PostScript or reference XObjects (6.2.9-1 to -3)
        # - fonts: a non-symbolic TrueType font has WinAnsi or MacRoman
        #   encoding, a symbolic one no /Encoding (6.2.11.6-2, -3); CMaps
        #   other than the predefined ones of ISO 32000-1, Table 118, are
        #   embedded (6.2.11.3.3-1)
        #
        # ACTIONS stays a list of forbidden types: PDF/A's allow-list
        # (6.5.1-1) cannot be applied to every dictionary with /S, since
        # page labels, soft masks, transparency groups, border styles and
        # structure elements use /S too and may leave out /Type.
        #
        # A PDF certified with DocMDP loses its certification with the
        # update. PDF/A allows DocMDP (6.1.12), so that is no PDF/A check.
        NOT_CHECKED = [
          "every character shown has a glyph in its font, in fonts the glyph checks do not read",
          "colours beyond the DeviceCMYK check, e.g. DeviceRGB next to a CMYK output intent (ISO 19005-3, 6.2.4.3)",
          "transparency and blend modes",
          "inline images, but for their colour space",
          "the font dictionaries agree with their font programs, e.g. glyph widths",
          "every other rule of ISO 19005-3",
        ].freeze
      end
    end
  end
end
