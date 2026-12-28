require "digest"
require "zlib"

module Zugpferd
  module PDF
    module Incremental
      # An incremental update (ISO 32000-1, 7.5.6): the input's bytes stay
      # as they are, and new or changed objects follow them with their own
      # xref section and a trailer that points back with /Prev.
      #
      # @example
      #   update = Update.new(source)
      #   ref = update.add({Type: :Example})
      #   update.replace(catalog_ref, catalog.merge(Example: ref))
      #   update.to_s(Root: catalog_ref)
      class Update
        # Widths of the xref stream fields: type, offset, generation.
        XREF_STREAM_WIDTHS = [1, 4, 2].freeze

        # @param source [Source]
        def initialize(source)
          @source = source
          @next_id = source.size
          @bodies = {} # object number => [generation, body]
        end

        # Adds a new object.
        #
        # @return [PDF::Reader::Reference]
        def add(object)
          store(new_reference, Serializer.dump(object))
        end

        # Adds a new stream.
        #
        # @param dictionary [Hash] without /Length, which is set here
        # @param data [String] the stream's bytes, already filtered
        # @return [PDF::Reader::Reference]
        def add_stream(dictionary, data)
          data = data.b
          body = Serializer.dump(dictionary.merge(Length: data.bytesize)) + "\nstream\n".b + data + "\nendstream".b
          store(new_reference, body)
        end

        # Replaces an object of the input. The new version keeps its number
        # and generation.
        def replace(reference, object)
          store(reference, Serializer.dump(object))
        end

        # @return [String] the MD5 digest of the input and the objects added
        #   or replaced, so it differs for each version of the file: for the
        #   second element of the trailer's /ID (ISO 32000-1, 14.4)
        def digest
          digest = Digest::MD5.new
          digest << @source.bytes
          @bodies.sort.each { |id, (generation, body)| digest << "#{id} #{generation} obj\n" << body }
          digest.digest
        end

        # @return [Boolean] true if nothing has been added or replaced
        def empty?
          @bodies.empty?
        end

        # @param trailer [Hash] /Root, /Info, /ID; /Size and /Prev are set here
        # @return [String] the input followed by the update, binary
        def to_s(trailer)
          out = @source.bytes.dup
          out << "\n" unless out.end_with?("\n", "\r")

          offsets = {}
          @bodies.each do |id, (generation, body)|
            offsets[id] = [out.bytesize, generation]
            out << "#{id} #{generation} obj\n".b << body << "\nendobj\n".b
          end

          trailer = trailer.merge(Prev: @source.startxref)
          xref_at = out.bytesize
          if @source.xref_stream?
            out << xref_stream(offsets, trailer, xref_at)
          else
            out << xref_table(offsets, trailer)
          end
          out << "startxref\n#{xref_at}\n%%EOF\n".b
        end

        private

        def new_reference
          reference = ::PDF::Reader::Reference.new(@next_id, 0)
          @next_id += 1
          reference
        end

        def store(reference, body)
          @bodies[reference.id] = [reference.gen, body]
          reference
        end

        def xref_table(offsets, trailer)
          out = +"xref\n".b
          consecutive_runs(offsets.keys).each do |run|
            out << "#{run.first} #{run.size}\n"
            run.each { |id| out << format("%010d %05d n\r\n", *offsets.fetch(id)) }
          end
          out << "trailer\n" << Serializer.dump(trailer.merge(Size: @next_id)) << "\n"
        end

        # A PDF whose newest section is an xref stream gets one too, so the
        # file does not switch between the two forms.
        def xref_stream(offsets, trailer, xref_at)
          xref_id = @next_id
          offsets = offsets.merge(xref_id => [xref_at, 0])
          runs = consecutive_runs(offsets.keys)
          rows = runs.flatten.map do |id|
            offset, generation = offsets.fetch(id)
            raise IncrementalEmbedder::Unsupported, "PDFs larger than 4 GiB are not supported" if offset > 0xFFFF_FFFF

            [1, offset, generation].pack("CNn")
          end
          data = Zlib::Deflate.deflate(rows.join)
          dictionary = trailer.merge(
            Type: :XRef, Size: xref_id + 1, W: XREF_STREAM_WIDTHS,
            Index: runs.flat_map { |run| [run.first, run.size] },
            Filter: :FlateDecode, Length: data.bytesize
          )
          "#{xref_id} 0 obj\n".b + Serializer.dump(dictionary) + "\nstream\n".b + data + "\nendstream\nendobj\n".b
        end

        def consecutive_runs(ids)
          ids.sort.chunk_while { |a, b| b == a + 1 }.to_a
        end
      end
    end
  end
end
