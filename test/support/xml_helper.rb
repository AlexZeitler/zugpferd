module XmlHelper
  UBL_NS = {
    "ubl" => "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2",
    "cac" => "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
    "cbc" => "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
  }.freeze

  CII_NS = {
    "rsm" => "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100",
    "ram" => "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100",
    "udt" => "urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100",
    "qdt" => "urn:un:unece:uncefact:data:standard:QualifiedDataType:100",
  }.freeze

  def parse_xml(xml_string)
    Nokogiri::XML(xml_string) { |config| config.strict }
  end

  # Sets the element at +xpath+ in +xml+ to +value+ and returns the XML
  def replace_text(xml, xpath, value, namespaces)
    doc = parse_xml(xml)
    node = doc.at_xpath(xpath, namespaces)
    flunk "#{xpath} not found" unless node
    node.content = value
    doc.to_xml
  end

  # Removes the element at +xpath+ from +xml+ and returns the XML
  def remove_element(xml, xpath, namespaces)
    doc = parse_xml(xml)
    node = doc.at_xpath(xpath, namespaces)
    flunk "#{xpath} not found" unless node
    node.remove
    doc.to_xml
  end

  def xpath_text(doc, xpath, namespaces = UBL_NS)
    doc.at_xpath(xpath, namespaces)&.text
  end
end
