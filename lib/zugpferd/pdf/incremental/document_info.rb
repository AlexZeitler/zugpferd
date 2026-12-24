require "date"

module Zugpferd
  module PDF
    module Incremental
      # The entries of a PDF's Info dictionary that PDF/A requires the XMP
      # metadata to repeat, decoded to UTF-8. Dates are XMP dates. A missing
      # entry is nil.
      DocumentInfo = Data.define(:title, :author, :subject, :keywords, :creator, :producer,
                                 :creation_date, :mod_date)

      # Reopened rather than given as a block to Data.define: a constant set
      # in that block would land in the enclosing module.
      class DocumentInfo
        # PDFDocEncoding differs from Latin-1 at these codes (ISO 32000-1, Annex D).
        PDF_DOC_ENCODING = {
          0x18 => "˘", 0x19 => "ˇ", 0x1A => "ˆ", 0x1B => "˙", 0x1C => "˝", 0x1D => "˛", 0x1E => "˚", 0x1F => "˜",
          0x80 => "•", 0x81 => "†", 0x82 => "‡", 0x83 => "…", 0x84 => "—", 0x85 => "–", 0x86 => "ƒ", 0x87 => "⁄",
          0x88 => "‹", 0x89 => "›", 0x8A => "−", 0x8B => "‰", 0x8C => "„", 0x8D => "“", 0x8E => "”", 0x8F => "‘",
          0x90 => "’", 0x91 => "‚", 0x92 => "™", 0x93 => "ﬁ", 0x94 => "ﬂ", 0x95 => "Ł", 0x96 => "Œ", 0x97 => "Š",
          0x98 => "Ÿ", 0x99 => "Ž", 0x9A => "ı", 0x9B => "ł", 0x9C => "œ", 0x9D => "š", 0x9E => "ž", 0xA0 => "€",
        }.freeze

        # D:YYYYMMDDHHmmSSOHH'mm' (ISO 32000-1, 7.9.4): everything after the
        # year is optional, and so are the apostrophes. "Z00'00'" also
        # occurs for UTC.
        PDF_DATE = /\AD:(\d{4})(\d{2})?(\d{2})?(\d{2})?(\d{2})?(\d{2})?(?:([Zz])(?:00'?(?:00'?)?)?|([+-])(\d{2})'?(?:(\d{2})'?)?)?\z/

        # @param info [Hash{Symbol => Object}] the Info dictionary as pdf-reader returns it
        # @return [DocumentInfo]
        def self.from_dictionary(info)
          new(
            title: text(info[:Title]),
            author: text(info[:Author]),
            subject: text(info[:Subject]),
            keywords: text(info[:Keywords]),
            creator: text(info[:Creator]),
            producer: text(info[:Producer]),
            creation_date: xmp_date(text(info[:CreationDate])),
            mod_date: xmp_date(text(info[:ModDate]))
          )
        end

        # Decodes a PDF text string: UTF-16BE or UTF-8 with a byte order
        # mark, otherwise PDFDocEncoding.
        #
        # @return [String, nil] UTF-8, or nil if the value is no string
        def self.text(value)
          return nil unless value.is_a?(String)

          bytes = value.b
          if bytes.start_with?("\xFE\xFF".b)
            bytes.byteslice(2..).force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8)
          elsif bytes.start_with?("\xEF\xBB\xBF".b)
            bytes.byteslice(3..).force_encoding(Encoding::UTF_8).scrub
          else
            bytes.each_byte.map do |byte|
              PDF_DOC_ENCODING.fetch(byte) { byte.chr(Encoding::ISO_8859_1).encode(Encoding::UTF_8) }
            end.join
          end
        rescue EncodingError
          nil
        end

        # Converts a PDF date such as "D:20241231120000+01'00'" to the XMP
        # form "2024-12-31T12:00:00+01:00". Missing parts default as
        # ISO 32000 says: month and day to 01, time to 00.
        #
        # @return [String, nil] nil if the value is no PDF date, e.g. one
        #   with a 13th month or text after the date
        def self.xmp_date(value)
          match = value && PDF_DATE.match(value)
          return nil unless match

          year, month, day, hour, minute, second, utc, sign, offset_hours, offset_minutes = match.captures
          return nil unless valid_date?(year, month, day, hour, minute, second, offset_hours, offset_minutes)

          date = "#{year}-#{month || "01"}-#{day || "01"}T#{hour || "00"}:#{minute || "00"}:#{second || "00"}"
          if utc
            "#{date}Z"
          elsif sign
            "#{date}#{sign}#{offset_hours}:#{offset_minutes || "00"}"
          else
            date
          end
        end

        def self.valid_date?(year, month, day, hour, minute, second, offset_hours, offset_minutes)
          Date.valid_date?(year.to_i, (month || 1).to_i, (day || 1).to_i) &&
            hour.to_i < 24 && minute.to_i < 60 && second.to_i < 60 &&
            offset_hours.to_i < 24 && offset_minutes.to_i < 60
        end
        private_class_method :valid_date?
      end
    end
  end
end
