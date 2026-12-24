module Zugpferd
  module PDF
    module Incremental
      # Adds an entry to the /EmbeddedFiles name tree, keeping the
      # attachments the input already has.
      class NameTree
        # @param source [Source]
        def initialize(source)
          @source = source
        end

        # @param names [Hash] the catalog's /Names dictionary, resolved
        # @param key [String] the attachment name
        # @param value [PDF::Reader::Reference] the file specification
        # @return [Hash] a copy of names with the entry added
        # @raise [IncrementalEmbedder::Unsupported] for a tree with /Kids
        # @raise [IncrementalEmbedder::EmbedError] if the name is taken
        def with_embedded_file(names, key, value)
          tree = @source.dictionary(names[:EmbeddedFiles])
          if tree.key?(:Kids)
            raise IncrementalEmbedder::Unsupported, "An /EmbeddedFiles name tree with /Kids is not supported"
          end

          pairs = @source.array(tree[:Names]).each_slice(2).map { |name, spec| [@source.resolve(name), spec] }
          if pairs.any? { |name, _| name.is_a?(String) && name.b == key.b }
            raise IncrementalEmbedder::EmbedError, "The PDF already has an attachment named #{key}"
          end

          # Keys of a name tree are sorted by their bytes (ISO 32000-1, 7.9.6).
          pairs << [key.b, value]
          pairs.sort_by! { |name, _| name.to_s.b }
          names.merge(EmbeddedFiles: { Names: pairs.flatten(1) })
        end
      end
    end
  end
end
