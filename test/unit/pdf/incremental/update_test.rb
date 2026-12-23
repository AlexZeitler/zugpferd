require "test_helper"
require "zugpferd/pdf"
require "pdf/reader"

class IncrementalUpdateTest < Minitest::Test
  Incremental = Zugpferd::PDF::Incremental
  PRODUCERS = File.expand_path("../../../fixtures/pdf/producers", __dir__)

  def setup
    @input = PdfBuilder.new.render_page(content: "0 0 m 10 10 l S")
    @source = Incremental::Source.new(@input)
  end

  def test_keeps_the_input_bytes
    output = update_catalog(@source)

    assert output.start_with?(@input)
  end

  def test_points_back_to_the_previous_xref_section
    objects = PDF::Reader::ObjectHash.new(StringIO.new(update_catalog(@source)))

    assert_equal @source.startxref, objects.trailer[:Prev]
  end

  def test_new_and_replaced_objects_read_back
    objects = PDF::Reader::ObjectHash.new(StringIO.new(update_catalog(@source)))
    catalog = objects.deref_hash(objects.trailer[:Root])

    assert_equal "added", objects.deref_hash(catalog[:Example])[:Text]
    assert_equal :Catalog, catalog[:Type]
    assert_equal @source.size + 1, objects.trailer[:Size]
  end

  def test_xref_table_entries_point_at_their_objects
    output = update_catalog(@source)
    table = output.byteslice(output.rindex("\nxref\n")..)
    entries = table.scan(/^(\d+) (\d+)\n((?:\d{10} \d{5} n\r\n)+)/)

    refute_empty entries
    entries.each do |first, _count, rows|
      rows.scan(/(\d{10}) (\d{5}) n/).each_with_index do |(offset, generation), index|
        assert output.byteslice(offset.to_i, 20).start_with?("#{first.to_i + index} #{generation.to_i} obj")
      end
    end
  end

  def test_streams_get_their_length
    update = Incremental::Update.new(@source)
    stream = update.add_stream({ Type: :Metadata }, "<xmp/>")
    output = update.to_s(Root: @source.trailer[:Root])

    data = PDF::Reader::ObjectHash.new(StringIO.new(output)).deref_stream(stream).unfiltered_data
    assert_equal "<xmp/>", data
  end

  def test_writes_an_xref_stream_after_an_xref_stream
    source = Incremental::Source.new(File.binread(File.join(PRODUCERS, "qpdf-object-streams.pdf")))
    assert source.xref_stream?

    output = update_catalog(source)
    startxref = output[/startxref\s+(\d+)\s+%%EOF\s*\z/, 1].to_i
    objects = PDF::Reader::ObjectHash.new(StringIO.new(output))

    refute_equal "xref", output.byteslice(startxref, 4)
    assert_match(/\A\d+ 0 obj\n<<.*\/Type \/XRef/, output.byteslice(startxref, 200))
    assert_equal "added", objects.deref_hash(objects.deref_hash(objects.trailer[:Root])[:Example])[:Text]
  end

  def test_writes_an_xref_table_after_an_xref_table
    output = update_catalog(@source)
    startxref = output[/startxref\s+(\d+)\s+%%EOF\s*\z/, 1].to_i

    assert_equal "xref", output.byteslice(startxref, 4)
  end

  def test_digest_follows_the_input_and_the_objects
    digest = ->(source, text) do
      update = Incremental::Update.new(source)
      update.add(Text: text.b)
      update.digest
    end
    other = Incremental::Source.new(PdfBuilder.new.render_page(content: "0 0 m 20 20 l S"))

    assert_equal digest.call(@source, "a"), digest.call(@source, "a")
    refute_equal digest.call(@source, "a"), digest.call(@source, "b")
    refute_equal digest.call(@source, "a"), digest.call(other, "a")
  end

  private

  def update_catalog(source)
    update = Incremental::Update.new(source)
    added = update.add(Text: "added".b)
    root = source.trailer[:Root]
    update.replace(root, source.dictionary(root).merge(Example: added))
    update.to_s(Root: root)
  end
end
