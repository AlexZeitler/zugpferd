require "stringio"

module Zugpferd
  module PDF
    module Incremental
      # The input PDF: its bytes, and its objects as pdf-reader's public
      # ObjectHash reads them. pdf-reader handles classic xref tables, xref
      # streams, object streams, hybrid files and stream filters.
      class Source
        MAX_REFERENCE_HOPS = 16
        # PDF/A-2 and PDF/A-3 require a PDF 1.x header (ISO 19005-3, 6.1.2),
        # and an incremental update cannot change it.
        HEADER = /\A%PDF-1\.[0-7]/

        # @return [String] the input, binary
        attr_reader :bytes
        # @return [Hash{Symbol => Object}] the newest trailer, or xref stream dictionary
        attr_reader :trailer
        # @return [Integer] the offset after the last startxref
        attr_reader :startxref

        # @param bytes [String]
        # @raise [IncrementalEmbedder::EmbedError] if the input is not a PDF
        # @raise [IncrementalEmbedder::Unsupported] if it is encrypted or not PDF 1.x
        def initialize(bytes)
          @bytes = bytes.b
          # Only a PDF must reach pdf-reader, and PDF/A requires the header at byte 0.
          raise IncrementalEmbedder::EmbedError, "Input is not a PDF (no %PDF- header)" unless @bytes.start_with?("%PDF-")
          unless @bytes.match?(HEADER)
            raise IncrementalEmbedder::Unsupported,
              Checks::HEADER.problem("file header", "#{@bytes[/\A%PDF-[\d.]+/]} is no PDF 1.x, which PDF/A requires")
          end

          @startxref = find_startxref
          # pdf-reader decrypts a PDF with an empty user password and raises
          # for any other; either way, the PDF is encrypted.
          begin
            @objects = ::PDF::Reader::ObjectHash.new(StringIO.new(@bytes))
          rescue ::PDF::Reader::EncryptedPDFError
            raise_encrypted
          end
          @trailer = @objects.trailer
          raise_encrypted if @trailer.key?(:Encrypt)
        end

        # @return [Boolean] true if the newest xref section is an xref stream,
        #   so the update has to write one too
        def xref_stream?
          @bytes.byteslice(@startxref, 4) != "xref"
        end

        # @return [Integer] the next free object number
        def size
          @trailer.fetch(:Size)
        end

        # Follows references until a direct object.
        def resolve(value)
          MAX_REFERENCE_HOPS.times do
            return value unless value.is_a?(::PDF::Reader::Reference)

            value = @objects[value]
          end
          raise IncrementalEmbedder::EmbedError, "Reference chain longer than #{MAX_REFERENCE_HOPS} hops"
        end

        # @return [Hash] the dictionary, a stream's dictionary, or {} for anything else
        def dictionary(value)
          value = resolve(value)
          case value
          when Hash then value
          when ::PDF::Reader::Stream then value.hash
          else {}
          end
        end

        # @return [Array] the array, or [] for anything else
        def array(value)
          value = resolve(value)
          value.is_a?(Array) ? value : []
        end

        # @return [PDF::Reader::Stream, nil]
        def stream(value)
          value = resolve(value)
          value.is_a?(::PDF::Reader::Stream) ? value : nil
        end

        # Yields each object of the PDF: reference and value.
        def each_object(&block)
          @objects.each(&block)
        end

        # @return [Array<PDF::Reader::Reference>] the pages, in order
        def page_references
          @objects.page_references
        end

        # @param number [Integer] counted from 1
        # @return [PDF::Reader::Page] the page, to walk its content
        def page(number)
          ::PDF::Reader::Page.new(@objects, number)
        end

        # Yields every dictionary in the PDF, the ones written inline in
        # other objects included, with the indirect object it sits in.
        # References are not followed, so each dictionary comes once.
        #
        # @yieldparam reference [PDF::Reader::Reference] the containing object
        # @yieldparam dictionary [Hash]
        # @yieldparam indirect [Boolean] true if the dictionary is that object itself
        def each_dictionary
          @objects.each do |reference, object|
            root = object.is_a?(::PDF::Reader::Stream) ? object.hash : object
            walk(root) { |dictionary| yield reference, dictionary, dictionary.equal?(root) }
          end
        end


        private

        def raise_encrypted
          raise IncrementalEmbedder::Unsupported, Checks::ENCRYPTION.problem("trailer", "the PDF is encrypted")
        end

        def walk(value, &block)
          case value
          when Hash
            yield value
            value.each_value { |child| walk(child, &block) }
          when Array
            value.each { |child| walk(child, &block) }
          when ::PDF::Reader::Stream
            walk(value.hash, &block)
          end
        end

        def find_startxref
          tail = @bytes.byteslice([@bytes.bytesize - 1024, 0].max..)
          match = tail.match(/startxref\s+(\d+)\s+%%EOF\s*\z/)
          raise IncrementalEmbedder::EmbedError, "No startxref at the end of the PDF" unless match

          match[1].to_i
        end
      end
    end
  end
end
