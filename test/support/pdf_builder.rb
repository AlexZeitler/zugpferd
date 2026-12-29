require "zlib"

# Writes small PDFs with attachments, for extractor cases that Ghostscript
# never produces: split name trees, extra or duplicate attachments, /F-only
# file specs, unusual filters.
class PdfBuilder
  def initialize
    @objects = []
  end

  # @return [String] an indirect reference, e.g. "3 0 R"
  def add(body)
    @objects << body
    "#{@objects.size} 0 R"
  end

  # Reserves an object number for a body set later, so objects can refer to
  # each other in a cycle.
  def reserve
    @objects << nil
    @objects.size
  end

  def set(number, body)
    @objects[number - 1] = body
    "#{number} 0 R"
  end

  def stream(dict, data)
    add("<< #{dict} /Length #{data.bytesize} >>\nstream\n".b + data.b + "\nendstream".b)
  end

  # A file specification with its embedded file. Pass uf: nil or f: nil to
  # leave a key out; uf may be a hex string such as "<FEFF0066...>".
  def attachment(xml, uf: nil, f: nil, filter: :flate)
    data, filter_entry =
      case filter
      when :flate then [Zlib::Deflate.deflate(xml), "/Filter /FlateDecode"]
      when :none then [xml, ""]
      else [xml, "/Filter /#{filter}"]
      end
    file = stream("/Type /EmbeddedFile /Subtype /text#2Fxml #{filter_entry}", data)

    names = ""
    names += " /F #{pdf_string(f)}" if f
    names += " /UF #{pdf_string(uf)}" if uf
    add("<< /Type /Filespec#{names} /EF << /F #{file} /UF #{file} >> /AFRelationship /Data >>")
  end

  # @param af [Array<String>] file spec references for the catalog's /AF
  # @param embedded_files [String, nil] reference to the EmbeddedFiles name tree root
  def render(af: [], embedded_files: nil, metadata: nil)
    pages = add("<< /Type /Pages /Kids [] /Count 0 >>")
    catalog = "<< /Type /Catalog /Pages #{pages}"
    catalog += " /AF [#{af.join(" ")}]" if af.any?
    catalog += " /Names << /EmbeddedFiles #{embedded_files} >>" if embedded_files
    catalog += " /Metadata #{stream("/Type /Metadata /Subtype /XML", metadata)}" if metadata
    write(add(catalog + " >>"))
  end

  # A one-page document, for embedder cases.
  #
  # @param content [String] the page's content stream, unfiltered
  # @param resources [String] the page's /Resources dictionary
  # @param page [String] more entries for the page dictionary, e.g. "/Annots [5 0 R]"
  # @param catalog [String] more entries for the catalog
  # @param trailer [String] more entries for the trailer
  def render_page(content: "", resources: "<< >>", page: "", catalog: "", trailer: "")
    contents = stream("", content)
    pages = reserve
    page_ref = add("<< /Type /Page /Parent #{pages} 0 R /MediaBox [0 0 595 842] /Resources #{resources} " \
                   "/Contents #{contents} #{page} >>")
    set(pages, "<< /Type /Pages /Kids [#{page_ref}] /Count 1 >>")
    write(add("<< /Type /Catalog /Pages #{pages} 0 R #{catalog} >>"), trailer: trailer)
  end

  # A one-page document whose XMP metadata declares a PDF/A part. The
  # content is not PDF/A; the embedder only reads the declaration.
  #
  # @param part [Integer, nil] nil for XMP without a declaration
  # @param form [Symbol] :element, or :attribute as Ghostscript writes it
  def render_pdfa(part: 2, conformance: "B", form: :element, catalog: "", **options)
    metadata = stream("/Type /Metadata /Subtype /XML", self.class.xmp(part: part, conformance: conformance, form: form))
    render_page(catalog: "/Metadata #{metadata} #{catalog}", **options)
  end

  def self.xmp(part: 2, conformance: "B", form: :element, extra: "")
    declaration =
      if part.nil?
        %(<rdf:Description rdf:about=""/>)
      elsif form == :attribute
        %(<rdf:Description rdf:about="" pdfaid:part="#{part}" pdfaid:conformance="#{conformance}"/>)
      else
        %(<rdf:Description rdf:about=""><pdfaid:part>#{part}</pdfaid:part>) +
          %(<pdfaid:conformance>#{conformance}</pdfaid:conformance></rdf:Description>)
      end
    <<~XMP
      <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
      <x:xmpmeta xmlns:x="adobe:ns:meta/">
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/"
        xmlns:dc="http://purl.org/dc/elements/1.1/">
      #{declaration}
      <rdf:Description rdf:about=""><dc:title><rdf:Alt><rdf:li xml:lang="x-default">Rechnung</rdf:li></rdf:Alt></dc:title></rdf:Description>
      #{extra}
      </rdf:RDF>
      </x:xmpmeta>
      <?xpacket end="w"?>
    XMP
  end

  def name_tree(pairs)
    add("<< /Names [#{pairs.map { |name, ref| "#{pdf_string(name)} #{ref}" }.join(" ")}] >>")
  end

  private

  def write(root, trailer: "")
    out = "%PDF-1.7\n%\xE2\xE3\xCF\xD3\n".b
    offsets = @objects.each_with_index.map do |body, index|
      offset = out.bytesize
      out << "#{index + 1} 0 obj\n".b << body.b << "\nendobj\n".b
      offset
    end

    xref = out.bytesize
    out << "xref\n0 #{@objects.size + 1}\n0000000000 65535 f \n".b
    offsets.each { |offset| out << format("%010d 00000 n \n", offset).b }
    out << "trailer\n<< /Size #{@objects.size + 1} /Root #{root} #{trailer}>>\nstartxref\n#{xref}\n%%EOF\n".b
  end

  def pdf_string(value)
    value.start_with?("<") ? value : "(#{value})"
  end
end
