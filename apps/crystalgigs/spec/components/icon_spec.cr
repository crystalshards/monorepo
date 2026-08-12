require "../spec_helper"

# These outlines replaced a hosted icon font, so the failure modes changed. A
# missing glyph used to be a blank square from the font; now it is a name that
# resolves to nothing, and a mistyped viewBox distorts an icon silently instead
# of failing to load. Both are cheap to catch here.
private def render(name : String, classes : String = "") : String
  Icon.new(name: name, classes: classes).render_to_string
end

describe Icon do
  it "draws the named glyph with its own viewBox" do
    # Font Awesome ranges from 320 to 640 units wide on a 512 unit em square, so
    # a shared viewBox would stretch half the set.
    html = render("location-dot")

    html.should contain("<svg")
    html.should contain(%(viewBox="0 0 384 512"))
    html.should contain("<path d=")
  end

  it "hides itself from assistive technology" do
    # Every call site pairs the glyph with text that already carries the
    # meaning, so announcing it would repeat the label.
    html = render("location-dot")

    html.should contain(%(aria-hidden="true"))
    html.should contain(%(focusable="false"))
  end

  it "keeps the caller's classes alongside the base class" do
    # The colour and spacing rules in app.css hang off the call site's class,
    # so dropping it would leave the glyph unstyled.
    html = render("location-dot", classes: "icon")

    html.should contain(%(class="icon-glyph icon"))
  end

  it "omits the trailing space when the caller passes no classes" do
    render("location-dot").should contain(%(class="icon-glyph"))
  end

  it "raises on a name it has no outline for" do
    # Better than an empty inline element that looks like a layout bug.
    expect_raises(ArgumentError, /no glyph named/) do
      render("not-a-real-icon")
    end
  end

  it "carries a complete outline for every glyph it declares" do
    # The map is generated. A truncated path still parses as Crystal and still
    # renders an <svg>, and would only show up as a mangled icon on one page.
    Icon::GLYPHS.each do |name, (view_box, outline)|
      view_box.should match(/\A0 0 \d+ 512\z/)
      outline.should start_with("M")
      outline.size.should be > 100

      html = render(name)
      html.should contain(%(viewBox="#{view_box}"))
      html.should contain(outline)
    end
  end
end
