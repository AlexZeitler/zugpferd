require "zlib"

module Zugpferd
  module PDF
    module Incremental
      # The sRGB output intent for a PDF the caller declares PDF/A that has
      # none. It is the profile the Ghostscript embedder uses as well.
      module OutputIntent
        ICC_PROFILE_PATH = File.expand_path("../../../../vendor/zugferd/default_rgb.icc", __dir__)

        module_function

        # @param source [Source]
        # @return [Boolean] true if a PDF/A output intent of the input has a
        #   CMYK profile: its ICC header names the colour space at byte 16
        def cmyk?(source)
          source.array(source.dictionary(source.trailer[:Root])[:OutputIntents]).any? do |reference|
            intent = source.dictionary(reference)
            profile = source.stream(intent[:DestOutputProfile])
            source.resolve(intent[:S]) == :GTS_PDFA1 && profile&.unfiltered_data&.byteslice(16, 4) == "CMYK"
          end
        end

        # Adds the sRGB profile and an output intent for it.
        #
        # @param update [Update]
        # @return [PDF::Reader::Reference] the output intent
        # @raise [IncrementalEmbedder::EmbedError] if the profile is missing
        def add_srgb_to(update)
          unless File.exist?(ICC_PROFILE_PATH)
            raise IncrementalEmbedder::EmbedError, "ICC profile not found at #{ICC_PROFILE_PATH}. Run bin/setup-schemas."
          end

          profile = update.add_stream({ N: 3, Filter: :FlateDecode }, Zlib::Deflate.deflate(File.binread(ICC_PROFILE_PATH)))
          update.add(
            Type: :OutputIntent,
            S: :GTS_PDFA1,
            OutputConditionIdentifier: "sRGB".b,
            Info: "sRGB IEC61966-2.1".b,
            DestOutputProfile: profile
          )
        end
      end
    end
  end
end
