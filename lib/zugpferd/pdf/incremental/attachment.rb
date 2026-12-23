require "digest"
require "zlib"

module Zugpferd
  module PDF
    module Incremental
      # The invoice XML as an embedded file with its file specification,
      # as zugferd.ps writes it, with the /AFRelationship of the profile.
      class Attachment
        DESCRIPTION = "ZUGFeRD electronic invoice".b

        # @param profile [Profile]
        # @param xml [String]
        # @param modified_at [Time] written as the file's /ModDate
        def initialize(profile:, xml:, modified_at:)
          @profile = profile
          @xml = xml.b
          @modified_at = modified_at
        end

        # Adds the embedded file stream and the file specification.
        #
        # @param update [Update]
        # @return [PDF::Reader::Reference] the file specification
        def add_to(update)
          file = update.add_stream(
            {
              Type: :EmbeddedFile,
              Subtype: :"text/xml",
              Filter: :FlateDecode,
              Params: { ModDate: pdf_date, Size: @xml.bytesize, CheckSum: Digest::MD5.digest(@xml) },
            },
            Zlib::Deflate.deflate(@xml)
          )
          update.add(
            Type: :Filespec,
            F: @profile.file_name.b,
            UF: utf16(@profile.file_name),
            Desc: DESCRIPTION,
            AFRelationship: @profile.af_relationship,
            EF: { F: file, UF: file }
          )
        end

        private

        def utf16(text)
          "\xFE\xFF".b + text.encode(Encoding::UTF_16BE).b
        end

        def pdf_date
          offset = @modified_at.utc_offset
          sign = offset.negative? ? "-" : "+"
          zone = format("%s%02d'%02d'", sign, offset.abs / 3600, offset.abs % 3600 / 60)
          @modified_at.strftime("D:%Y%m%d%H%M%S").b + zone.b
        end
      end
    end
  end
end
