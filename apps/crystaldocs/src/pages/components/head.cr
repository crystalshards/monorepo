class Components::Head < Lucky::BaseComponent
  needs page_title : String

  # IBM Plex, three cuts with distinct jobs: Condensed for the vertical, cut
  # feel of headings, Sans for reading, Mono for versions and counts because
  # those are data rather than prose.
  FONT_HREF = "https://fonts.googleapis.com/css2" \
              "?family=IBM+Plex+Sans+Condensed:wght@600;700" \
              "&family=IBM+Plex+Sans:wght@400;500;600" \
              "&family=IBM+Plex+Mono:wght@400;500" \
              "&display=swap"

  PRISM = "https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0"

  def render
    head do
      meta charset: "utf-8"
      meta name: "viewport", content: "width=device-width, initial-scale=1"
      title "#{page_title} - CrystalDocs.org"
      meta name: "description", content: "Crystal shard documentation hosting"

      # Light is the default; the stylesheet inverts under prefers-color-scheme.
      meta name: "color-scheme", content: "light dark"

      tag "link", rel: "preconnect", href: "https://fonts.googleapis.com"
      tag "link", rel: "preconnect", href: "https://fonts.gstatic.com", crossorigin: "anonymous"
      tag "link", rel: "stylesheet", href: FONT_HREF
      tag "link", rel: "stylesheet", href: asset("css/app.css")

      # Syntax highlighting with Prism.js.
      #
      # Both themes used to load unconditionally, so Tomorrow won everywhere and
      # light mode never got its own palette. Scoping each to its scheme fixes
      # that and takes the non-matching one off the critical path, because a
      # stylesheet whose media query does not match is not render blocking.
      tag "link", rel: "stylesheet", href: "#{PRISM}/themes/prism.min.css",
        media: "(prefers-color-scheme: light)"
      tag "link", rel: "stylesheet", href: "#{PRISM}/themes/prism-tomorrow.min.css",
        media: "(prefers-color-scheme: dark)"

      # prism-crystal is Prism.languages.extend("ruby", ...), so without
      # prism-ruby it threw "Cannot read properties of undefined (reading
      # 'operator')" on every page here and the Crystal grammar never
      # registered. This was highlighting that had never worked.
      tag "script", src: "#{PRISM}/prism.min.js", defer: "defer"
      tag "script", src: "#{PRISM}/components/prism-ruby.min.js", defer: "defer"
      tag "script", src: "#{PRISM}/components/prism-crystal.min.js", defer: "defer"

      # Progressive enhancement, and only that. The sidebar tree is
      # <details>/<summary> and its current branch is opened server side; this
      # adds the filter field's behaviour and nothing else, and no-ops on every
      # page that has no sidebar.
      tag "script", src: asset("js/docs_nav.js"), defer: "defer"

      csrf_meta_tags
    end
  end
end
