require "nokogiri"
require "stringio"

# What a reader sees of an embedded invoice, read back from a PDF: the
# attachment, its file specification, and the ZUGFeRD / Factur-X XMP
# values. Every embedder must produce the same, so the tests compare these
# rather than bytes; Ghostscript rewrites the whole PDF, the incremental
# embedder appends to it.
class EmbeddedInvoice
  XMP_NAMESPACES = {
    "pdfaid" => "http://www.aiim.org/pdfa/ns/id/",
    "pdfaSchema" => "http://www.aiim.org/pdfa/ns/schema#",
  }.freeze
  INVOICE_PROPERTIES = %w[ConformanceLevel DocumentFileName DocumentType Version].freeze

  attr_reader :file_name, :xml, :af_relationship, :description, :subtype, :size, :mod_date, :xmp

  # @param bytes [String] a PDF with one invoice in the catalog's /AF
  def initialize(bytes)
    require "pdf/reader"
    @objects = PDF::Reader::ObjectHash.new(StringIO.new(bytes))
    catalog = deref(@objects.trailer[:Root])
    spec = deref(Array(deref(catalog[:AF])).first)
    stream = deref(deref(spec[:EF])[:F])

    @file_name = decode(deref(spec[:UF]) || deref(spec[:F]))
    @af_relationship = deref(spec[:AFRelationship])
    @description = deref(spec[:Desc])
    @subtype = deref(stream.hash[:Subtype])
    @size = deref(deref(stream.hash[:Params])[:Size])
    @mod_date = deref(deref(stream.hash[:Params])[:ModDate])
    @xml = stream.unfiltered_data.b
    @xmp = read_xmp(deref(catalog[:Metadata]).unfiltered_data)
  end

  # @return [Hash] everything above, for one assert_equal
  def to_h
    { file_name: file_name, xml: xml, af_relationship: af_relationship, description: description,
      subtype: subtype, size: size, mod_date: mod_date, xmp: xmp }
  end

  private

  # Ghostscript writes /AF entries that point to an object holding another
  # reference, so references are followed until a direct object.
  def deref(value)
    16.times do
      return value unless value.is_a?(PDF::Reader::Reference)

      value = @objects[value]
    end
    raise "Reference chain too long"
  end

  def decode(text)
    bytes = text.to_s.b
    return bytes.byteslice(2..).force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8) if bytes.start_with?("\xFE\xFF".b)

    bytes.force_encoding(Encoding::UTF_8)
  end

  def read_xmp(packet)
    document = Nokogiri::XML(packet)
    schema = document.at_xpath("//pdfaSchema:schema/..", XMP_NAMESPACES)
    namespace = schema.at_xpath("pdfaSchema:namespaceURI", XMP_NAMESPACES).text
    values = INVOICE_PROPERTIES.to_h do |name|
      [name, document.at_xpath("//*[local-name()='#{name}' and namespace-uri()='#{namespace}']")&.text]
    end

    {
      pdfa_part: pdfaid(document, "part"),
      pdfa_conformance: pdfaid(document, "conformance"),
      schema: schema.at_xpath("pdfaSchema:schema", XMP_NAMESPACES).text,
      namespace: namespace,
      prefix: schema.at_xpath("pdfaSchema:prefix", XMP_NAMESPACES).text,
      values: values,
    }
  end

  # XMP allows a simple property as an element or as an attribute of
  # rdf:Description; Ghostscript writes the attribute form.
  def pdfaid(document, name)
    (document.at_xpath("//pdfaid:#{name}", XMP_NAMESPACES) || document.at_xpath("//@pdfaid:#{name}", XMP_NAMESPACES))&.text
  end
end
