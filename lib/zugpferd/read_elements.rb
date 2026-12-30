require_relative "reader"

module Zugpferd
  # The elements of an invoice a reader took a value from, to find those it
  # did not.
  #
  # It looks at elements with a text, not at attributes. An element is not
  # reported either if the syntax binding fixes its value, e.g. "VAT" as the
  # tax scheme, or if it repeats a value read at the same place, e.g. the
  # payment means code of a second credit transfer: nothing is lost then.
  class ReadElements
    # @param root [Nokogiri::XML::Element] the root element
    def initialize(root)
      @root = root
      @read = {}
    end

    # @param element [Nokogiri::XML::Node, nil]
    # @return [Nokogiri::XML::Node, nil] +element+
    def add(element)
      @read[element.pointer_id] = element if element
      element
    end

    # @param element [Nokogiri::XML::Node, nil] one whose value was not taken after all
    # @return [void]
    def remove(element)
      @read.delete(element.pointer_id) if element
    end

    # @param fixed [String] the XPath of the elements with a fixed value
    # @param namespaces [Hash{String => String}] the prefixes in +fixed+
    # @return [Array<Reader::Unread>] in the order of the document
    def unread(fixed, namespaces)
      known = @root.xpath(fixed, namespaces).to_h { |element| [element.pointer_id, element] }
      values = @read.values.to_h { |element| [[place(element), element.text], true] }
      @root.xpath("//*[not(*)][normalize-space()]").filter_map do |element|
        next if @read.key?(element.pointer_id) || known.key?(element.pointer_id)
        next if values.key?([place(element), element.text])

        Reader::Unread.new(path: element.path, name: element.name, value: element.text)
      end
    end

    private

    # The path without the positions, the same for each repetition
    def place(element)
      element.path.gsub(/\[\d+\]/, "")
    end
  end
end
