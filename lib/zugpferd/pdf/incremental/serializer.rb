module Zugpferd
  module PDF
    module Incremental
      # Writes PDF objects in the types pdf-reader returns, so that objects
      # read from the input can be written back unchanged:
      #
      # - Symbol: a name, e.g. :Catalog => /Catalog
      # - String: a string, always written as hex, so bytes need no escaping
      # - PDF::Reader::Reference: an indirect reference
      # - Hash with Symbol keys, Array, Integer, Float, true, false, nil
      module Serializer
        # Bytes a name writes as #xx: delimiters, whitespace, # itself and
        # anything outside the printable ASCII range (ISO 32000-1, 7.3.5).
        NAME_ESCAPE = %r{[^!-~]|[#()<>\[\]{}/%]}n

        module_function

        # @return [String] binary
        def dump(object)
          case object
          when Hash then dump_dictionary(object)
          when Array then "[#{object.map { |item| dump(item) }.join(" ")}]"
          when Symbol then dump_name(object)
          when String then "<#{object.b.unpack1("H*")}>"
          when Integer then object.to_s
          when Float then dump_float(object)
          when true then "true"
          when false then "false"
          when nil then "null"
          when ::PDF::Reader::Reference then "#{object.id} #{object.gen} R"
          else raise ArgumentError, "Cannot write #{object.class} as a PDF object"
          end.b
        end

        def dump_dictionary(hash)
          "<<#{hash.map { |key, value| "#{dump_name(key)} #{dump(value)}" }.join(" ")}>>"
        end

        def dump_name(name)
          "/#{name.to_s.b.gsub(NAME_ESCAPE) { |char| format("#%02X", char.ord) }}"
        end

        # PDF has no exponent notation, and a real needs no trailing zeros.
        def dump_float(value)
          raise ArgumentError, "Cannot write #{value} as a PDF number" unless value.finite?

          format("%.6f", value).sub(/\.?0+\z/, "")
        end
      end
    end
  end
end
