require "nokogiri"

module Zugpferd
  module PDF
    module Incremental
      # The input's XMP metadata packet. Reads its PDF/A declaration and
      # returns a copy with the invoice added: part 3, the ZUGFeRD /
      # Factur-X extension schema and values. Everything else in the packet
      # is kept as it is.
      class XmpPacket
        NAMESPACES = {
          "x" => "adobe:ns:meta/",
          "rdf" => "http://www.w3.org/1999/02/22-rdf-syntax-ns#",
          "pdfaid" => "http://www.aiim.org/pdfa/ns/id/",
          "pdfaExtension" => "http://www.aiim.org/pdfa/ns/extension/",
          "pdfaSchema" => "http://www.aiim.org/pdfa/ns/schema#",
          "pdfaProperty" => "http://www.aiim.org/pdfa/ns/property#",
        }.freeze

        # @!attribute [r] part
        #   @return [Integer] e.g. 2 for PDF/A-2
        # @!attribute [r] conformance
        #   @return [String] e.g. "B"
        Declaration = Data.define(:part, :conformance)

        # @param xml [String] the metadata stream's content
        # @raise [IncrementalEmbedder::EmbedError] if it is not well-formed XML
        def initialize(xml)
          @document = Nokogiri::XML(xml) { |config| config.strict.nonet }
        rescue Nokogiri::XML::SyntaxError => e
          raise IncrementalEmbedder::EmbedError, "The PDF's XMP metadata is not well-formed: #{e.message}"
        end

        # A new packet for a PDF without XMP metadata: it declares PDF/A-3b
        # and repeats the Info dictionary's entries, as PDF/A requires.
        #
        # @param info [DocumentInfo]
        # @return [XmpPacket]
        def self.declaring(info)
          lines = []
          lines << language_alternative("dc:title", info.title) if info.title
          lines << "<dc:creator><rdf:Seq><rdf:li>#{escape(info.author)}</rdf:li></rdf:Seq></dc:creator>" if info.author
          lines << language_alternative("dc:description", info.subject) if info.subject
          lines << "<pdf:Keywords>#{escape(info.keywords)}</pdf:Keywords>" if info.keywords
          lines << "<pdf:Producer>#{escape(info.producer)}</pdf:Producer>" if info.producer
          lines << "<xmp:CreatorTool>#{escape(info.creator)}</xmp:CreatorTool>" if info.creator
          lines << "<xmp:CreateDate>#{info.creation_date}</xmp:CreateDate>" if info.creation_date
          lines << "<xmp:ModifyDate>#{info.mod_date}</xmp:ModifyDate>" if info.mod_date

          new(<<~XMP)
            <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
            <x:xmpmeta xmlns:x="adobe:ns:meta/">
            <rdf:RDF xmlns:rdf="#{NAMESPACES["rdf"]}">
            #{declaration_description}
            <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"
              xmlns:pdf="http://ns.adobe.com/pdf/1.3/" xmlns:xmp="http://ns.adobe.com/xap/1.0/">
            #{lines.join("\n")}
            </rdf:Description>
            </rdf:RDF>
            </x:xmpmeta>
            <?xpacket end="w"?>
          XMP
        end

        def self.declaration_description
          %(<rdf:Description rdf:about="" xmlns:rdf="#{NAMESPACES["rdf"]}" xmlns:pdfaid="#{NAMESPACES["pdfaid"]}">) +
            "<pdfaid:part>3</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance></rdf:Description>"
        end

        def self.language_alternative(tag, value)
          %(<#{tag}><rdf:Alt><rdf:li xml:lang="x-default">#{escape(value)}</rdf:li></rdf:Alt></#{tag}>)
        end

        # Also drops characters XML 1.0 does not allow, which a PDF string can hold.
        def self.escape(text)
          text.to_s.gsub(/[^\u0009\u000A\u000D\u0020-\uD7FF\uE000-\uFFFD\u{10000}-\u{10FFFF}]/, "").encode(xml: :text)
        end
        private_class_method :language_alternative, :escape

        # XMP writes a simple property as an element or as an attribute of
        # rdf:Description; Ghostscript, for one, uses the attribute.
        #
        # @return [Declaration, nil] nil if the packet declares no PDF/A part
        def declaration
          part = property("part")
          return nil unless part&.text&.match?(/\A\d+\z/)

          Declaration.new(part: part.text.to_i, conformance: property("conformance")&.text.to_s)
        end

        # A copy that declares PDF/A-3b, for a packet that declares no part.
        #
        # @return [XmpPacket]
        def with_declaration
          document = @document.dup
          rdf = document.at_xpath("//rdf:RDF", NAMESPACES)
          raise IncrementalEmbedder::EmbedError, "The PDF's XMP metadata has no rdf:RDF element" unless rdf

          rdf.add_child(fragment(self.class.declaration_description))
          XmpPacket.new(serialize(document))
        end

        # @param profile [Profile]
        # @return [String] the packet with part 3 and the invoice metadata, UTF-8
        # @raise [IncrementalEmbedder::EmbedError] if the packet already has
        #   metadata for this invoice namespace, or no rdf:RDF
        def with_invoice(profile)
          document = @document.dup
          rdf = document.at_xpath("//rdf:RDF", NAMESPACES)
          raise IncrementalEmbedder::EmbedError, "The PDF's XMP metadata has no rdf:RDF element" unless rdf
          if document.at_xpath("//*[namespace-uri()='#{profile.namespace_uri}']")
            raise IncrementalEmbedder::EmbedError, "The PDF's XMP metadata already has #{profile.family} values"
          end

          set_part(document)
          add_schema(document, rdf, profile)
          rdf.add_child(fragment(invoice_description(profile)))
          serialize(document)
        end

        private

        def property(name, document = @document)
          document.at_xpath("//pdfaid:#{name}", NAMESPACES) ||
            document.at_xpath("//rdf:Description/@pdfaid:#{name}", NAMESPACES)
        end

        def set_part(document)
          part = property("part", document)
          if part.is_a?(Nokogiri::XML::Attr)
            part.value = "3"
          else
            part.content = "3"
          end
        end

        # Adds the extension schema to the packet's schema list, or a list
        # of its own if the packet has none.
        def add_schema(document, rdf, profile)
          bag = document.at_xpath("//pdfaExtension:schemas/rdf:Bag", NAMESPACES)
          if bag
            bag.add_child(fragment(schema_item(profile)).at_xpath("//rdf:li", NAMESPACES))
          else
            rdf.add_child(fragment(schema_description(profile)))
          end
        end

        # Parses a snippet with the namespaces it needs and returns its root
        # element, ready to be added to the packet.
        def fragment(xml)
          Nokogiri::XML(xml) { |config| config.strict.nonet }.root
        end

        def schema_description(profile)
          <<~XML
            <rdf:Description rdf:about="" #{namespace_declarations}>
              <pdfaExtension:schemas>
                <rdf:Bag>
            #{schema_item_body(profile)}
                </rdf:Bag>
              </pdfaExtension:schemas>
            </rdf:Description>
          XML
        end

        def schema_item(profile)
          "<rdf:Bag #{namespace_declarations}>#{schema_item_body(profile)}</rdf:Bag>"
        end

        def schema_item_body(profile)
          <<~XML
            <rdf:li rdf:parseType="Resource">
              <pdfaSchema:schema>#{profile.schema_name}</pdfaSchema:schema>
              <pdfaSchema:namespaceURI>#{profile.namespace_uri}</pdfaSchema:namespaceURI>
              <pdfaSchema:prefix>#{profile.prefix}</pdfaSchema:prefix>
              <pdfaSchema:property>
                <rdf:Seq>
            #{property_item("DocumentFileName", "Name of the embedded XML invoice file")}
            #{property_item("DocumentType", "INVOICE")}
            #{property_item("Version", "The actual version of the #{profile.family} XML schema")}
            #{property_item("ConformanceLevel", "The conformance level of the embedded #{profile.family} data")}
                </rdf:Seq>
              </pdfaSchema:property>
            </rdf:li>
          XML
        end

        def property_item(name, description)
          <<~XML
            <rdf:li rdf:parseType="Resource">
              <pdfaProperty:name>#{name}</pdfaProperty:name>
              <pdfaProperty:valueType>Text</pdfaProperty:valueType>
              <pdfaProperty:category>external</pdfaProperty:category>
              <pdfaProperty:description>#{description}</pdfaProperty:description>
            </rdf:li>
          XML
        end

        def invoice_description(profile)
          prefix = profile.prefix
          <<~XML
            <rdf:Description rdf:about="" xmlns:rdf="#{NAMESPACES["rdf"]}" xmlns:#{prefix}="#{profile.namespace_uri}">
              <#{prefix}:ConformanceLevel>#{profile.xmp_conformance_level.encode(xml: :text)}</#{prefix}:ConformanceLevel>
              <#{prefix}:DocumentFileName>#{profile.file_name}</#{prefix}:DocumentFileName>
              <#{prefix}:DocumentType>INVOICE</#{prefix}:DocumentType>
              <#{prefix}:Version>#{profile.version_value}</#{prefix}:Version>
            </rdf:Description>
          XML
        end

        def namespace_declarations
          %w[rdf pdfaExtension pdfaSchema pdfaProperty].map { |prefix| %(xmlns:#{prefix}="#{NAMESPACES[prefix]}") }.join(" ")
        end

        # Writes the packet's nodes, the xpacket processing instructions
        # included, without an XML declaration in front of them.
        def serialize(document)
          document.children.map { |node| node.to_xml(encoding: "UTF-8") }.join("\n") + "\n"
        end
      end
    end
  end
end
