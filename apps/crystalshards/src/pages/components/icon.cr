# Font Awesome Free 6.5.2 outlines, inlined as SVG instead of loaded from the
# hosted stylesheet.
#
# Measured by Lighthouse against the live site, the hosted build cost 19,585 bytes
# of render-blocking CSS on a third-party origin (1,142 ms of the critical path)
# plus a 157,107 byte fa-solid-900.woff2 on every page, to draw the 5 glyphs
# below. These outlines total 1,571 bytes of path data and travel with the HTML
# that already had to arrive, so the icon set now costs no extra request, no font
# download, and no flash of invisible text.
#
# Icons: Font Awesome Free 6.5.2, CC BY 4.0. https://fontawesome.com
class Icon < Lucky::BaseComponent
  # The Font Awesome icon name, without the "fa-" prefix.
  needs name : String
  # Extra classes for the call site's own layout and colour rules.
  needs classes : String = ""

  # viewBox and outline per glyph. Font Awesome draws on a 512-unit em square
  # with per-icon widths, so the viewBox has to travel with the path.
  GLYPHS = {
    "arrow-right"      => {"0 0 448 512", "M438.6 278.6c12.5-12.5 12.5-32.8 0-45.3l-160-160c-12.5-12.5-32.8-12.5-45.3 0s-12.5 32.8 0 45.3L338.8 224 32 224c-17.7 0-32 14.3-32 32s14.3 32 32 32l306.7 0L233.4 393.4c-12.5 12.5-12.5 32.8 0 45.3s32.8 12.5 45.3 0l160-160z"},
    "down-long"        => {"0 0 320 512", "M2 334.5c-3.8 8.8-2 19 4.6 26l136 144c4.5 4.8 10.8 7.5 17.4 7.5s12.9-2.7 17.4-7.5l136-144c6.6-7 8.4-17.2 4.6-26s-12.5-14.5-22-14.5l-72 0 0-288c0-17.7-14.3-32-32-32L128 0C110.3 0 96 14.3 96 32l0 288-72 0c-9.6 0-18.2 5.7-22 14.5z"},
    "magnifying-glass" => {"0 0 512 512", "M416 208c0 45.9-14.9 88.3-40 122.7L502.6 457.4c12.5 12.5 12.5 32.8 0 45.3s-32.8 12.5-45.3 0L330.7 376c-34.4 25.2-76.8 40-122.7 40C93.1 416 0 322.9 0 208S93.1 0 208 0S416 93.1 416 208zM208 352a144 144 0 1 0 0-288 144 144 0 1 0 0 288z"},
    "rectangle-ad"     => {"0 0 576 512", "M64 32C28.7 32 0 60.7 0 96V416c0 35.3 28.7 64 64 64H512c35.3 0 64-28.7 64-64V96c0-35.3-28.7-64-64-64H64zM229.5 173.3l72 144c5.9 11.9 1.1 26.3-10.7 32.2s-26.3 1.1-32.2-10.7L253.2 328H162.8l-5.4 10.7c-5.9 11.9-20.3 16.7-32.2 10.7s-16.7-20.3-10.7-32.2l72-144c4.1-8.1 12.4-13.3 21.5-13.3s17.4 5.1 21.5 13.3zM208 237.7L186.8 280h42.3L208 237.7zM392 256a24 24 0 1 0 0 48 24 24 0 1 0 0-48zm24-43.9V184c0-13.3 10.7-24 24-24s24 10.7 24 24v96 48c0 13.3-10.7 24-24 24c-6.6 0-12.6-2.7-17-7c-9.4 4.5-19.9 7-31 7c-39.8 0-72-32.2-72-72s32.2-72 72-72c8.4 0 16.5 1.4 24 4.1z"},
    "star"             => {"0 0 576 512", "M316.9 18C311.6 7 300.4 0 288.1 0s-23.4 7-28.8 18L195 150.3 51.4 171.5c-12 1.8-22 10.2-25.7 21.7s-.7 24.2 7.9 32.7L137.8 329 113.2 474.7c-2 12 3 24.2 12.9 31.3s23 8 33.8 2.3l128.3-68.5 128.3 68.5c10.8 5.7 23.9 4.9 33.8-2.3s14.9-19.3 12.9-31.3L438.5 329 542.7 225.9c8.6-8.5 11.7-21.2 7.9-32.7s-13.7-19.9-25.7-21.7L381.2 150.3 316.9 18z"},
  }

  def render
    view_box, outline = GLYPHS[@name]? ||
                        raise ArgumentError.new("Icon has no glyph named #{@name.inspect}")

    tag "svg", options: svg_attributes(view_box) do
      tag "path", d: outline
    end
  end

  # Every call site is decorative: the adjacent text carries the meaning, which
  # is why these are hidden from assistive technology rather than labelled.
  private def svg_attributes(view_box : String)
    {
      "class"       => css_classes,
      "viewBox"     => view_box,
      "xmlns"       => "http://www.w3.org/2000/svg",
      "aria-hidden" => "true",
      "focusable"   => "false",
    }
  end

  private def css_classes : String
    @classes.blank? ? "icon-glyph" : "icon-glyph #{@classes}"
  end
end
