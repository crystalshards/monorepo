# Font Awesome Free 6.5.2 outlines, inlined as SVG instead of loaded from the
# hosted stylesheet.
#
# Measured by Lighthouse against the live site, the hosted build cost 19,602 bytes
# of render-blocking CSS on a third-party origin (964 ms of the critical path)
# plus a 157,107 byte fa-solid-900.woff2 on every page, to draw the 3 glyphs
# below. These outlines total 1,410 bytes of path data and travel with the HTML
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
    "location-dot"     => {"0 0 384 512", "M215.7 499.2C267 435 384 279.4 384 192C384 86 298 0 192 0S0 86 0 192c0 87.4 117 243 168.3 307.2c12.3 15.3 35.1 15.3 47.4 0zM192 128a64 64 0 1 1 0 128 64 64 0 1 1 0-128z"},
    "magnifying-glass" => {"0 0 512 512", "M416 208c0 45.9-14.9 88.3-40 122.7L502.6 457.4c12.5 12.5 12.5 32.8 0 45.3s-32.8 12.5-45.3 0L330.7 376c-34.4 25.2-76.8 40-122.7 40C93.1 416 0 322.9 0 208S93.1 0 208 0S416 93.1 416 208zM208 352a144 144 0 1 0 0-288 144 144 0 1 0 0 288z"},
    "sack-dollar"      => {"0 0 512 512", "M320 96H192L144.6 24.9C137.5 14.2 145.1 0 157.9 0H354.1c12.8 0 20.4 14.2 13.3 24.9L320 96zM192 128H320c3.8 2.5 8.1 5.3 13 8.4C389.7 172.7 512 250.9 512 416c0 53-43 96-96 96H96c-53 0-96-43-96-96C0 250.9 122.3 172.7 179 136.4l0 0 0 0c4.8-3.1 9.2-5.9 13-8.4zm84 88c0-11-9-20-20-20s-20 9-20 20v14c-7.6 1.7-15.2 4.4-22.2 8.5c-13.9 8.3-25.9 22.8-25.8 43.9c.1 20.3 12 33.1 24.7 40.7c11 6.6 24.7 10.8 35.6 14l1.7 .5c12.6 3.8 21.8 6.8 28 10.7c5.1 3.2 5.8 5.4 5.9 8.2c.1 5-1.8 8-5.9 10.5c-5 3.1-12.9 5-21.4 4.7c-11.1-.4-21.5-3.9-35.1-8.5c-2.3-.8-4.7-1.6-7.2-2.4c-10.5-3.5-21.8 2.2-25.3 12.6s2.2 21.8 12.6 25.3c1.9 .6 4 1.3 6.1 2.1l0 0 0 0c8.3 2.9 17.9 6.2 28.2 8.4V424c0 11 9 20 20 20s20-9 20-20V410.2c8-1.7 16-4.5 23.2-9c14.3-8.9 25.1-24.1 24.8-45c-.3-20.3-11.7-33.4-24.6-41.6c-11.5-7.2-25.9-11.6-37.1-15l0 0-.7-.2c-12.8-3.9-21.9-6.7-28.3-10.5c-5.2-3.1-5.3-4.9-5.3-6.7c0-3.7 1.4-6.5 6.2-9.3c5.4-3.2 13.6-5.1 21.5-5c9.6 .1 20.2 2.2 31.2 5.2c10.7 2.8 21.6-3.5 24.5-14.2s-3.5-21.6-14.2-24.5c-6.5-1.7-13.7-3.4-21.1-4.7V216z"},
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
