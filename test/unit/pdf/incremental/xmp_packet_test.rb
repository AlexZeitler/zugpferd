require "test_helper"
require "zugpferd/pdf"

class IncrementalXmpPacketTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental
  NAMESPACES = Incremental::XmpPacket::NAMESPACES.merge(
    "dc" => "http://purl.org/dc/elements/1.1/",
    "fx" => "urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#",
    "zf" => "urn:zugferd:pdfa:CrossIndustryDocument:invoice:2p0#"
  )

  # --- Declaration ---

  def test_reads_a_declaration_written_as_elements
    declaration = packet(PdfBuilder.xmp(part: 2, conformance: "U")).declaration

    assert_equal 2, declaration.part
    assert_equal "U", declaration.conformance
  end

  def test_reads_a_declaration_written_as_attributes
    declaration = packet(PdfBuilder.xmp(part: 3, conformance: "B", form: :attribute)).declaration

    assert_equal 3, declaration.part
    assert_equal "B", declaration.conformance
  end

  def test_has_no_declaration_without_pdfaid
    assert_nil packet(PdfBuilder.xmp(part: nil)).declaration
  end

  def test_rejects_xmp_that_is_not_well_formed
    assert_raises(Zugpferd::PDF::IncrementalEmbedder::EmbedError) { packet("<x:xmpmeta>") }
  end

  # --- Declaring PDF/A-3b for the caller ---

  def test_builds_a_packet_that_repeats_the_info_dictionary
    info = Incremental::DocumentInfo.new(title: "Rechnung & Co", author: nil, subject: nil, keywords: nil,
      creator: "Chromium", producer: "Skia/PDF m156", creation_date: "2024-12-31T12:00:00Z", mod_date: nil)
    packet = Incremental::XmpPacket.declaring(info)
    xml = parse(packet.with_invoice(profile))

    assert_equal [3, "B"], [packet.declaration.part, packet.declaration.conformance]
    assert_equal "Rechnung & Co", xml.at_xpath("//dc:title/rdf:Alt/rdf:li", NAMESPACES).text
    assert_equal "Skia/PDF m156", xml.at_xpath("//*[local-name()='Producer']").text
    assert_equal "Chromium", xml.at_xpath("//*[local-name()='CreatorTool']").text
    assert_equal "2024-12-31T12:00:00Z", xml.at_xpath("//*[local-name()='CreateDate']").text
  end

  def test_adds_a_declaration_to_a_packet_without_one
    packet = packet(PdfBuilder.xmp(part: nil)).with_declaration

    assert_equal [3, "B"], [packet.declaration.part, packet.declaration.conformance]
    assert_equal "Rechnung", parse(packet.with_invoice(profile)).at_xpath("//dc:title/rdf:Alt/rdf:li", NAMESPACES).text
  end

  # --- Adding the invoice ---

  def test_raises_the_part_to_3_and_keeps_the_conformance
    %i[element attribute].each do |form|
      updated = packet(packet(PdfBuilder.xmp(part: 2, conformance: "U", form: form)).with_invoice(profile))

      assert_equal 3, updated.declaration.part, form
      assert_equal "U", updated.declaration.conformance, form
    end
  end

  def test_keeps_the_rest_of_the_packet
    xml = parse(packet(PdfBuilder.xmp).with_invoice(profile))

    assert_equal "Rechnung", xml.at_xpath("//dc:title/rdf:Alt/rdf:li", NAMESPACES).text
  end

  def test_adds_the_factur_x_values
    xml = parse(packet(PdfBuilder.xmp).with_invoice(profile(level: "XRECHNUNG")))

    assert_equal "XRECHNUNG", xml.at_xpath("//fx:ConformanceLevel", NAMESPACES).text
    assert_equal "xrechnung.xml", xml.at_xpath("//fx:DocumentFileName", NAMESPACES).text
    assert_equal "INVOICE", xml.at_xpath("//fx:DocumentType", NAMESPACES).text
    assert_equal "1.0", xml.at_xpath("//fx:Version", NAMESPACES).text
    assert_equal "Factur-X PDFA Extension Schema", xml.at_xpath("//pdfaSchema:schema", NAMESPACES).text
  end

  def test_adds_the_zugferd_values
    xml = parse(packet(PdfBuilder.xmp).with_invoice(profile(version: "2p0")))

    assert_equal "zugferd-invoice.xml", xml.at_xpath("//zf:DocumentFileName", NAMESPACES).text
    assert_equal "ZUGFeRD PDFA Extension Schema", xml.at_xpath("//pdfaSchema:schema", NAMESPACES).text
  end

  def test_adds_the_schema_to_an_existing_schema_list
    existing = <<~XML
      <rdf:Description rdf:about="" xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/"
        xmlns:pdfaSchema="http://www.aiim.org/pdfa/ns/schema#">
        <pdfaExtension:schemas><rdf:Bag><rdf:li rdf:parseType="Resource">
          <pdfaSchema:schema>Other</pdfaSchema:schema>
        </rdf:li></rdf:Bag></pdfaExtension:schemas>
      </rdf:Description>
    XML
    xml = parse(packet(PdfBuilder.xmp(extra: existing)).with_invoice(profile))

    assert_equal 1, xml.xpath("//pdfaExtension:schemas", NAMESPACES).size
    assert_equal %w[Other Factur-X\ PDFA\ Extension\ Schema], xml.xpath("//pdfaSchema:schema", NAMESPACES).map(&:text)
  end

  def test_refuses_a_packet_that_already_has_invoice_values
    existing = %(<rdf:Description rdf:about="" xmlns:fx="#{NAMESPACES["fx"]}"><fx:Version>1.0</fx:Version></rdf:Description>)

    assert_raises(Zugpferd::PDF::IncrementalEmbedder::EmbedError) do
      packet(PdfBuilder.xmp(extra: existing)).with_invoice(profile)
    end
  end

  def test_stays_an_xmp_packet_without_an_xml_declaration
    output = packet(PdfBuilder.xmp).with_invoice(profile)

    assert output.start_with?("<?xpacket begin=\"\u{FEFF}\"")
    assert output.rstrip.end_with?("<?xpacket end=\"w\"?>")
    refute_includes output, "<?xml"
  end

  private

  def packet(xml)
    Incremental::XmpPacket.new(xml)
  end

  def parse(xml)
    Nokogiri::XML(xml) { |config| config.strict }
  end

  def profile(version: "2p1", level: "EN 16931")
    Zugpferd::PDF::Profile.new(version: version, conformance_level: level)
  end
end
