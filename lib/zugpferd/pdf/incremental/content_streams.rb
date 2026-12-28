module Zugpferd
  module PDF
    module Incremental
      # Walks what each page paints, operator by operator, and checks the
      # rules that need the content streams read: {Checks::DEVICE_CMYK},
      # {Checks::NOTDEF} and {Checks::GLYPHS}. It follows the form XObjects a page paints and
      # walks the annotations' appearance streams. Their scope says how far
      # each reaches.
      class ContentStreams
        # @param source [Source]
        # @param cmyk_allowed [Boolean] true if the output intent's profile is CMYK
        def initialize(source, cmyk_allowed:)
          @source = source
          @check_cmyk = !cmyk_allowed && !default_cmyk?
          @problems = []
        end

        # @return [Array<String>] one message per rule broken, place and cause
        def problems
          @source.page_references.each_index do |index|
            page = @source.page(index + 1)
            location = "page #{index + 1}"
            Painter.new(self, page, location).walk(page)
            appearances(page, location)
          end
          @problems.uniq
        end

        # @!visibility private
        attr_reader :source

        # @!visibility private
        def check_cmyk?
          @check_cmyk
        end

        # @!visibility private
        def report(problem)
          @problems << problem
        end

        private

        # A DefaultCMYK colour space makes DeviceCMYK device independent
        # where it applies. It is rare, so where the file has one, the check
        # does not run at all rather than tracking where it applies.
        def default_cmyk?
          @source.each_dictionary { |_reference, dictionary, _indirect| return true if dictionary.key?(:DefaultCMYK) }
          false
        end

        # Every appearance stream of each annotation: /N, /R and /D, each a
        # stream or a dictionary of streams for the annotation's states.
        def appearances(page, location)
          @source.array(page.page_object[:Annots]).each do |reference|
            annotation = @source.dictionary(reference)
            subtype = @source.resolve(annotation[:Subtype])
            appearance = @source.dictionary(annotation[:AP])
            %i[N R D].each do |key|
              value = @source.resolve(appearance[key])
              streams = value.is_a?(Hash) ? value.values.map { |state| @source.resolve(state) } : [value]
              streams.grep(::PDF::Reader::Stream).each do |stream|
                Painter.new(self, page, "#{location}, #{subtype} annotation")
                  .walk(::PDF::Reader::FormXObject.new(page, stream))
              end
            end
          end
        end

        # The receiver for pdf-reader's Page#walk and FormXObject#walk: one
        # public method per operator it reads. Resources are looked up from
        # the innermost content stream outwards, as for a form XObject
        # without resources of its own.
        class Painter
          # Deeper nesting is taken as a form that paints itself.
          MAX_DEPTH = 16
          PRAWN_COLOURS = " (in Prawn: give colours as RGB hex)".freeze
          PRAWN_IMAGES = " (in Prawn: convert CMYK JPEGs to RGB)".freeze
          GLYPH_HINTS = {
            Checks::NOTDEF => "the .notdef glyph, e.g. for a character the font has no glyph for (in Chrome: install " \
                              "a font that has it)",
            Checks::GLYPHS => "a character its font program has no glyph for (in Prawn: fallback_fonts)",
          }.freeze

          def initialize(streams, page, location)
            @streams = streams
            @source = streams.source
            @page = page
            @location = location
            @contents = []
            @resources = {}
            @lookups = {}
            @font = nil
            @saved_fonts = []
          end

          # @param content [PDF::Reader::Page, PDF::Reader::FormXObject]
          def walk(content)
            return if @contents.size >= MAX_DEPTH

            @contents.push(content)
            begin
              content.walk(self)
            ensure
              @contents.pop
            end
          end

          # --- Graphics state: the font is part of it ---

          def save_graphics_state
            @saved_fonts.push(@font)
          end

          def restore_graphics_state
            @font = @saved_fonts.pop unless @saved_fonts.empty?
          end

          def set_text_font_and_size(label, _size)
            @font = label
          end

          # --- Text ---

          def show_text(string)
            text(string)
          end

          def move_to_next_line_and_show_text(string)
            text(string)
          end

          def set_spacing_next_line_show_text(_word_spacing, _character_spacing, string)
            text(string)
          end

          def show_text_with_positioning(items)
            items.grep(String).each { |string| text(string) }
          end

          # --- Colour ---

          def set_cmyk_color_for_stroking(*)
            cmyk("K operator", PRAWN_COLOURS)
          end

          def set_cmyk_color_for_nonstroking(*)
            cmyk("k operator", PRAWN_COLOURS)
          end

          def set_stroke_color_space(name, *)
            colour_space("CS", name)
          end

          def set_nonstroke_color_space(name, *)
            colour_space("cs", name)
          end

          def paint_area_with_shading_pattern(label, *)
            shading = @source.dictionary(resource(:shadings, label))
            cmyk("shading /#{label}") if cmyk_space?(shading[:ColorSpace])
          end

          # The inline image's dictionary, as key and value pairs.
          def begin_inline_image_data(*entries)
            dictionary = entries.each_slice(2).to_h
            space = dictionary[:CS] || dictionary[:ColorSpace]
            space = resource(:color_spaces, space) || space if space.is_a?(Symbol)
            cmyk("inline image") if cmyk_space?(space)
          end

          # --- XObjects ---

          def invoke_xobject(label)
            xobject = resource(:xobjects, label)
            return unless xobject

            case @source.resolve(xobject.hash[:Subtype])
            when :Image
              cmyk("image /#{label}", PRAWN_IMAGES) if cmyk_space?(xobject.hash[:ColorSpace])
            when :Form
              paint_form(xobject)
            end
          end

          private

          # Do saves and restores the graphics state around the form.
          def paint_form(xobject)
            font = @font
            depth = @saved_fonts.size
            walk(::PDF::Reader::FormXObject.new(@page, xobject))
            @saved_fonts.slice!(depth..)
            @font = font
          end

          def colour_space(operator, name)
            if name == :DeviceCMYK
              cmyk("#{operator} operator", PRAWN_COLOURS)
            elsif cmyk_space?(resource(:color_spaces, name))
              cmyk("colour space /#{name}")
            end
          end

          # DeviceCMYK itself, CMYK as an inline image abbreviates it, or an
          # Indexed colour space based on it.
          def cmyk_space?(space, depth = 0)
            space = @source.resolve(space)
            case space
            when :DeviceCMYK, :CMYK then true
            when Array
              depth < 4 && %i[Indexed I].include?(@source.resolve(space[0])) && cmyk_space?(space[1], depth + 1)
            else false
            end
          end

          def cmyk(what, hint = "")
            return unless @streams.check_cmyk?

            @streams.report(Checks::DEVICE_CMYK.problem(@location, "#{what} uses DeviceCMYK, which needs a CMYK " \
              "output intent#{hint}"))
          end

          def text(string)
            font = @font && resource(:fonts, @font)
            return unless font.is_a?(Hash)

            lookup = @lookups.fetch(font.object_id) { @lookups[font.object_id] = GlyphLookup.for(@source, font) }
            return unless lookup&.glyph_zero?(string)

            @streams.report(lookup.check.problem(@location,
              "text in font #{@source.resolve(font[:BaseFont])} shows #{GLYPH_HINTS.fetch(lookup.check)}"))
          end

          # pdf-reader reads a content stream's resources anew on each call,
          # so they are kept per content stream. Keyed by the object itself,
          # which also keeps its fonts alive for the lookups keyed by them.
          def resource(kind, label)
            @contents.reverse_each do |content|
              resources = (@resources[[content, kind]] ||= content.public_send(kind))
              return resources[label] if resources.key?(label)
            end
            nil
          end
        end
      end
    end
  end
end
