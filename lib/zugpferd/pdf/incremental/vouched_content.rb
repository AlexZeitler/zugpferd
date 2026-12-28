module Zugpferd
  module PDF
    module Incremental
      # Checks, for a PDF the caller vouches for, the PDF/A rules that can be
      # read off dictionary entries alone, so they are checked exactly:
      # {Checks::FONTS}, {Checks::ACTIONS} and {Checks::INTERPOLATE}. Their
      # scope says how far each reaches.
      #
      # What the content streams draw is not read; {Checks::NOT_CHECKED}
      # lists what that leaves out.
      class VouchedContent
        FORBIDDEN_ACTIONS = %i[Launch Sound Movie ResetForm ImportData Hide SetOCGState Rendition Trans GoTo3DView
                               JavaScript].freeze
        FONT_PROGRAMS = %i[FontFile FontFile2 FontFile3].freeze
        # Font subtypes that need a program; a Type 3 font draws its glyphs
        # with content streams, and a Type 0 font's program sits in its
        # descendant, which is checked on its own.
        PROGRAM_FONTS = %i[Type1 MMType1 TrueType CIDFontType0 CIDFontType2].freeze

        # @param source [Source]
        def initialize(source)
          @source = source
        end

        # @return [Array<String>] one message per rule broken
        def problems
          problems = []
          @source.each_dictionary do |reference, dictionary, _indirect|
            location = "object #{reference.id}"
            problems << font_problem(dictionary, location)
            problems << action_problem(dictionary, location)
            problems << Checks::INTERPOLATE.problem(location, "image with /Interpolate true") if image_interpolates?(dictionary)
          end
          problems.compact.uniq
        end

        private

        def font_problem(dictionary, location)
          return unless @source.resolve(dictionary[:Type]) == :Font
          return unless PROGRAM_FONTS.include?(@source.resolve(dictionary[:Subtype]))

          descriptor = @source.dictionary(dictionary[:FontDescriptor])
          return if FONT_PROGRAMS.any? { |key| descriptor.key?(key) }

          Checks::FONTS.problem(location, "font #{@source.resolve(dictionary[:BaseFont])} is not embedded " \
            "(in Prawn: register a TrueType font instead of the built-in Helvetica)")
        end

        # An action dictionary names its type in /S; /Type /Action is optional.
        def action_problem(dictionary, location)
          type = @source.resolve(dictionary[:S])
          return unless FORBIDDEN_ACTIONS.include?(type)
          return unless dictionary[:Type].nil? || @source.resolve(dictionary[:Type]) == :Action

          Checks::ACTIONS.problem(location, "#{type} action, which PDF/A does not allow")
        end

        def image_interpolates?(dictionary)
          @source.resolve(dictionary[:Subtype]) == :Image && @source.resolve(dictionary[:Interpolate]) == true
        end
      end
    end
  end
end
