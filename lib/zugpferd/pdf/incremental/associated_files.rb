require "set"

module Zugpferd
  module PDF
    module Incremental
      # Checks the files the input already embeds against the rules PDF/A-3
      # sets for them: {Checks::ATTACHMENTS}. PDF/A-2 does not require
      # these, so a PDF/A-2 input that the update raises to part 3 can break
      # them. They are structure, not content, so they are checked exactly.
      class AssociatedFiles
        # @param source [Source]
        def initialize(source)
          @source = source
        end

        # @return [Array<String>] one message per rule broken, empty if none
        def problems
          specs = []
          af_entries = []
          @source.each_dictionary do |reference, dictionary, indirect|
            specs << [indirect ? reference : nil, dictionary] if dictionary.key?(:EF)
            af_entries.concat(@source.array(dictionary[:AF])) if dictionary.key?(:AF)
          end
          return [] if specs.empty?

          listed_references = af_entries.grep(::PDF::Reader::Reference).to_set
          listed_inline = af_entries.grep(Hash)
          specs.flat_map do |reference, spec|
            listed = reference ? listed_references.include?(reference) : listed_inline.any? { |entry| entry.equal?(spec) || entry == spec }
            check(spec, listed)
          end
        end

        private

        def check(spec, listed)
          broken = []
          broken << "file specification has no /F" unless spec.key?(:F)
          broken << "file specification has no /UF" unless spec.key?(:UF)
          broken << "file specification has no /AFRelationship" unless spec.key?(:AFRelationship)
          broken << "is not listed in an /AF array" unless listed

          embedded = @source.dictionary(spec[:EF])
          stream = @source.dictionary(embedded[:UF] || embedded[:F])
          broken << "embedded file has no MIME type (/Subtype)" unless @source.resolve(stream[:Subtype]).is_a?(Symbol)

          location = "attachment #{file_name(spec)}"
          broken.map { |text| Checks::ATTACHMENTS.problem(location, text) }
        end

        def file_name(spec)
          DocumentInfo.text(@source.resolve(spec[:UF]) || @source.resolve(spec[:F])) || "(unnamed)"
        end
      end
    end
  end
end
