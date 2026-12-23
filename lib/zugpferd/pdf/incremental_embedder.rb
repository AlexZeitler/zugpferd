require "digest"
require_relative "base_embedder"
require_relative "incremental/checks"
require_relative "incremental/document_info"
require_relative "incremental/serializer"
require_relative "incremental/source"
require_relative "incremental/update"
require_relative "incremental/xmp_packet"
require_relative "incremental/associated_files"
require_relative "incremental/annotation_flags"
require_relative "incremental/annotation_appearances"
require_relative "incremental/vouched_content"
require_relative "incremental/glyph_lookup"
require_relative "incremental/content_streams"
require_relative "incremental/name_tree"
require_relative "incremental/attachment"
require_relative "incremental/output_intent"

module Zugpferd
  module PDF
    # Experimental: its API may change.
    #
    # {Embedder} with Ghostscript is and will stay the more accurate way:
    # it converts the PDF to PDF/A-3 and so produces a valid result from
    # input this class has to reject or trust. This class is not meant to
    # catch up with it and never will be. It exists for setups that cannot
    # run Ghostscript and whose PDFs already meet PDF/A.
    #
    # Embeds the invoice XML into a PDF/A without Ghostscript. It appends
    # the XML, its file specification and the updated XMP metadata as an
    # incremental update; the input's bytes stay as they are, and nothing
    # is converted or repaired.
    #
    # Someone has to vouch that the content meets PDF/A, because this
    # embedder does not read what the content streams draw:
    #
    # - by default the producer does: the PDF must declare PDF/A-2 or
    #   PDF/A-3 in its XMP metadata, as LibreOffice's PDF/A export does.
    # - with declare_pdfa: true the caller does, for a PDF that declares
    #   nothing, e.g. from Chrome (Ferrum, Grover) or Prawn. The embedder
    #   then also adds what such a PDF lacks and can write exactly: XMP
    #   metadata declaring PDF/A-3b, an sRGB output intent and a file
    #   identifier.
    #
    # What it can check exactly from the PDF's structure, it checks, and no
    # more: {CHECKS} lists each check with its clause of ISO 19005-3 and
    # how far it reaches, {NOT_CHECKED} what a vouched-for PDF may still
    # get wrong. A problem names its clause. A PDF that is vouched for but
    # does not meet PDF/A gives an output that does not either. To verify
    # the output, validate it with veraPDF ({Validation::PdfValidator}) for
    # the PDF/A and Mustangproject ({Validation::MustangValidator}) for the
    # invoice and its metadata.
    #
    # Works on a String or an IO and returns a String, so nothing touches
    # the file system. Needs the pdf-reader gem, which zugpferd does not
    # install for you:
    #
    #   gem "pdf-reader", "~> 2.16"
    #
    # @example A PDF/A export
    #   Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: File.binread("rechnung-pdfa.pdf"), xml: xml)
    # @example A Chrome PDF the caller vouches for
    #   Zugpferd::PDF::IncrementalEmbedder.new.embed(pdf: FerrumPdf.render_pdf(html: html), xml: xml, declare_pdfa: true)
    class IncrementalEmbedder
      # PDF/A parts whose rules PDF/A-3 keeps, so the update only raises the part.
      SUPPORTED_PARTS = [2, 3].freeze

      # @return [Array<Incremental::Check>] every check, with its clause and scope
      CHECKS = Incremental::Checks::ALL

      # @return [Array<String>] what a PDF the caller vouches for may still
      #   get wrong, because it is not checked
      NOT_CHECKED = Incremental::Checks::NOT_CHECKED

      class EmbedError < Zugpferd::Error; end
      class Unsupported < EmbedError; end
      class PdfReaderNotFound < Zugpferd::Error; end

      # The input is not vouched for as PDF/A, or breaks a rule this
      # embedder checks exactly.
      class NotPdfA < EmbedError
        # @return [Array<String>]
        attr_reader :problems

        # @param problems [Array<String>]
        def initialize(problems)
          @problems = problems
          super("The PDF cannot become PDF/A-3 as it is. Use Zugpferd::PDF::Embedder, which converts with " \
                "Ghostscript:\n#{problems.map { |problem| "- #{problem}" }.join("\n")}")
        end
      end

      # @param pdf [String, #read] the PDF, or an IO to read it from
      # @param xml [String] the invoice XML (CII or UBL)
      # @param version [String] "2p1" (default), "2p0", "1p0", "rc"
      # @param conformance_level [String] "EN 16931" (default), "BASIC", etc.
      # @param declare_pdfa [Boolean] true to vouch yourself that a PDF which
      #   declares no PDF/A part meets PDF/A-3b; ignored for a PDF that
      #   declares one
      # @param xml_modified_at [Time] when the XML was last modified, for the
      #   ModDate of the embedded file. Default: now
      # @return [String] the PDF/A-3 with the XML embedded, binary
      # @raise [ArgumentError] for an unknown version or conformance level,
      #   an xml_modified_at that is no Time, or a pdf that is neither a
      #   String nor an IO
      # @raise [PdfReaderNotFound] if the pdf-reader gem is not installed
      # @raise [NotPdfA] if nobody vouches for the PDF, it declares a part
      #   other than 2 or 3, or it breaks a rule checked here
      # @raise [Unsupported] for input this embedder cannot handle, e.g. an encrypted PDF
      # @raise [EmbedError] if the input is not a readable PDF
      def embed(pdf:, xml:, version: "2p1", conformance_level: "EN 16931", declare_pdfa: false,
        xml_modified_at: Time.now)
        raise ArgumentError, "xml_modified_at must be a Time, got #{xml_modified_at.class}" unless xml_modified_at.is_a?(Time)

        profile = Profile.new(version: version, conformance_level: conformance_level)
        bytes = read_input(pdf)
        load_pdf_reader!
        build(bytes, xml, profile, declare_pdfa, xml_modified_at)
      end

      private

      def read_input(pdf)
        bytes = if pdf.is_a?(String)
          pdf
        elsif pdf.respond_to?(:read)
          pdf.read
        else
          raise ArgumentError, "pdf must be a String or an IO, got #{pdf.class}"
        end
        raise ArgumentError, "PDF data is empty" if bytes.nil? || bytes.empty?

        bytes.b
      end

      # Kept apart from #embed: the rescue clause names pdf-reader
      # constants, which only exist once the gem is loaded.
      def build(bytes, xml, profile, declare_pdfa, xml_modified_at)
        source = Incremental::Source.new(bytes)
        catalog_ref = source.trailer[:Root]
        catalog = source.dictionary(catalog_ref)
        raise EmbedError, "The PDF has no catalog" if catalog.empty?

        xmp, declared_by_caller = vouched_xmp(source, catalog, declare_pdfa)
        problems = Incremental::AssociatedFiles.new(source).problems
        problems += vouched_problems(source) if declared_by_caller
        raise NotPdfA, problems if problems.any?

        update = Incremental::Update.new(source)
        filespec = Incremental::Attachment.new(profile: profile, xml: xml, modified_at: xml_modified_at).add_to(update)
        names = Incremental::NameTree.new(source).with_embedded_file(source.dictionary(catalog[:Names]),
          profile.file_name, filespec)
        # Stored unfiltered, as zugferd.ps and most producers do, so tools
        # that look for the XMP packet in the raw file find it.
        metadata = update.add_stream({ Type: :Metadata, Subtype: :XML }, xmp.with_invoice(profile).b)
        new_catalog = catalog.merge(Names: names, AF: source.array(catalog[:AF]) + [filespec], Metadata: metadata)
        if declared_by_caller && source.array(catalog[:OutputIntents]).empty?
          new_catalog[:OutputIntents] = [Incremental::OutputIntent.add_srgb_to(update)]
        end
        update.replace(catalog_ref, new_catalog)
        update.to_s(trailer(source, update))
      rescue ::PDF::Reader::MalformedPDFError, ::PDF::Reader::InvalidPageError => e
        raise EmbedError, "Cannot read the PDF: #{e.message}"
      rescue ::PDF::Reader::UnsupportedFeatureError => e
        raise Unsupported, "Cannot read the PDF: #{e.message}"
      end

      # @return [Array(Incremental::XmpPacket, Boolean)] the packet to add the
      #   invoice to, and whether the caller vouched for the PDF
      # @raise [NotPdfA] if nobody vouches for it, or it declares part 1
      def vouched_xmp(source, catalog, declare_pdfa)
        stream = source.stream(catalog[:Metadata])
        xmp = stream && Incremental::XmpPacket.new(stream.unfiltered_data)
        declaration = xmp&.declaration

        if declaration
          unless SUPPORTED_PARTS.include?(declaration.part)
            raise NotPdfA, ["the PDF declares PDF/A-#{declaration.part}; only PDF/A-2 and PDF/A-3 can become " \
                            "PDF/A-3 without a conversion"]
          end
          [xmp, false]
        elsif declare_pdfa
          info = Incremental::DocumentInfo.from_dictionary(source.dictionary(source.trailer[:Info]))
          [xmp ? xmp.with_declaration : Incremental::XmpPacket.declaring(info), true]
        else
          raise NotPdfA, ["the PDF declares no PDF/A part. If you vouch that it meets PDF/A-3b, pass " \
                          "declare_pdfa: true"]
        end
      end

      # The exact checks for a PDF the caller vouches for. What they cannot
      # check, the caller answers for.
      def vouched_problems(source)
        Incremental::AnnotationFlags.new(source).problems +
          Incremental::AnnotationAppearances.new(source).problems +
          Incremental::VouchedContent.new(source).problems +
          Incremental::ContentStreams.new(source, cmyk_allowed: Incremental::OutputIntent.cmyk?(source)).problems +
          output_intent_problems(source) +
          unconvertible_dates(source)
      end

      # The sRGB intent is added only to a PDF without output intents; next
      # to one with another profile it would break PDF/A.
      def output_intent_problems(source)
        intents = source.array(source.dictionary(source.trailer[:Root])[:OutputIntents])
        intents.filter_map do |intent|
          subtype = source.resolve(source.dictionary(intent)[:S])
          next if subtype == :GTS_PDFA1

          Incremental::Checks::OUTPUT_INTENT.problem("catalog /OutputIntents",
            "output intent #{subtype.inspect} is no PDF/A intent, and an sRGB one cannot be added next to it")
        end
      end

      # PDF/A requires the XMP metadata to repeat the Info dictionary's
      # dates; one that is no PDF date cannot be repeated.
      def unconvertible_dates(source)
        info = source.dictionary(source.trailer[:Info])
        %i[CreationDate ModDate].filter_map do |key|
          text = Incremental::DocumentInfo.text(source.resolve(info[key]))
          next if text.nil? || Incremental::DocumentInfo.xmp_date(text)

          Incremental::Checks::INFO_DATES.problem("Info /#{key}",
            "#{text.inspect} is no PDF date, so the XMP metadata cannot repeat it")
        end
      end

      # The trailer of an update repeats every entry of the previous one
      # but /Prev (ISO 32000-1, 7.5.6); Update sets /Prev and the new
      # /Size. An xref stream holds the trailer entries of Table 15 next to
      # its own (7.5.8.2), and pdf-reader reads exactly those. /XRefStm
      # gives the xref stream of one section of a hybrid file, which a
      # reader searches before /Prev (7.5.8.4), so it is not repeated.
      #
      # PDF/A requires a file identifier, and a PDF vouched for by the
      # caller may have none, e.g. from Chrome. The first element stays as
      # the permanent identifier; the second is based on the contents of
      # this version (14.4).
      def trailer(source, update)
        trailer = source.trailer.except(:Prev, :Size, :XRefStm)
        first = source.array(source.trailer[:ID]).first || Digest::MD5.digest(source.bytes)
        trailer[:ID] = [first, update.digest]
        trailer
      end

      def load_pdf_reader!
        require "pdf/reader"
      rescue LoadError
        raise PdfReaderNotFound,
          "Zugpferd::PDF::IncrementalEmbedder needs the pdf-reader gem. Add this line to your Gemfile:\n\n" \
          "  gem \"pdf-reader\", \"~> 2.16\""
      end
    end
  end
end
