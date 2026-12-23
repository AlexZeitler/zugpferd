module Zugpferd
  module PDF
    module Incremental
      # Tells whether a string shown in a font reaches glyph 0, for the two
      # kinds of font whose glyphs can be found exactly. Which rule that
      # breaks depends on the font, as veraPDF tells them apart:
      #
      # - a Type 0 font with the Identity-H or Identity-V encoding, as Chrome
      #   writes it: each two bytes are a CID, and /CIDToGIDMap gives its
      #   glyph. Glyph 0 is the .notdef glyph: {Checks::NOTDEF}. In a
      #   CIDFontType0 font, CID 0 is.
      # - a symbolic TrueType font without /Encoding, as Prawn writes it:
      #   each byte is looked up in the font program's (3,0) or (1,0) cmap
      #   (ISO 32000-1, 9.6.6.4). A code it maps to glyph 0 has no glyph in
      #   the font: {Checks::GLYPHS}.
      #
      # Other fonts are not checked.
      class GlyphLookup
        IDENTITY_ENCODINGS = %i[Identity-H Identity-V].freeze
        SYMBOLIC = 4 # bit 3 of the font descriptor's /Flags
        # A (3,0) cmap may hold the codes at any of these offsets.
        SYMBOL_RANGES = [0x0000, 0xF000, 0xF100, 0xF200].freeze

        # @return [Check] the rule a string that reaches glyph 0 breaks
        attr_reader :check

        # @param source [Source]
        # @param font [Hash] a font dictionary
        # @return [GlyphLookup, nil] nil for a font that is not checked
        def self.for(source, font)
          case source.resolve(font[:Subtype])
          when :Type0 then composite(source, font)
          when :TrueType then symbolic_true_type(source, font)
          end
        end

        def self.composite(source, font)
          return unless IDENTITY_ENCODINGS.include?(source.resolve(font[:Encoding]))

          descendant = source.dictionary(source.array(font[:DescendantFonts]).first)
          case source.resolve(descendant[:Subtype])
          when :CIDFontType0
            new(Checks::NOTDEF, 2) { |cid| cid }
          when :CIDFontType2
            map = source.resolve(descendant[:CIDToGIDMap])
            if map.nil? || map == :Identity
              new(Checks::NOTDEF, 2) { |cid| cid }
            elsif map.is_a?(::PDF::Reader::Stream)
              data = map.unfiltered_data
              # A CID beyond the map has no glyph given, so it is not decided here.
              new(Checks::NOTDEF, 2) do |cid|
                bytes = data.byteslice(2 * cid, 2)
                bytes.unpack1("n") if bytes&.bytesize == 2
              end
            end
          end
        end

        def self.symbolic_true_type(source, font)
          return if font.key?(:Encoding)

          descriptor = source.dictionary(font[:FontDescriptor])
          flags = source.resolve(descriptor[:Flags])
          return unless flags.is_a?(Integer) && flags.anybits?(SYMBOLIC)

          program = source.stream(descriptor[:FontFile2])
          tables = program && cmap_tables(program.unfiltered_data)
          windows = tables&.find { |table| table.platform_id == 3 && table.encoding_id == 0 }
          mac = tables&.find { |table| table.platform_id == 1 && table.encoding_id == 0 }
          return unless windows || mac

          new(Checks::GLYPHS, 1) do |code|
            glyphs = windows ? SYMBOL_RANGES.map { |offset| windows[offset + code] } : []
            glyphs << mac[code] if mac
            glyphs.find(&:positive?) || 0
          end
        end

        # ttfunk comes with pdf-reader. A font program it cannot read is not
        # checked: that is the font's own problem, not this check's.
        def self.cmap_tables(data)
          TTFunk::File.new(data).cmap.tables.select(&:supported?)
        rescue StandardError
          nil
        end
        private_class_method :composite, :symbolic_true_type, :cmap_tables

        # @param check [Check]
        # @param bytes_per_code [Integer] 2 for a CID, 1 for a byte
        # @yieldparam code [Integer]
        # @yieldreturn [Integer, nil] the glyph, or nil if unknown
        def initialize(check, bytes_per_code, &glyph)
          @check = check
          @bytes_per_code = bytes_per_code
          @glyph = glyph
        end

        # @param string [String] the operand of a text showing operator
        def glyph_zero?(string)
          codes = @bytes_per_code == 2 ? string.b.unpack("n*") : string.b.bytes
          codes.any? { |code| @glyph.call(code) == 0 }
        end
      end
    end
  end
end
