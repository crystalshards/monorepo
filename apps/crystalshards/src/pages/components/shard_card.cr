class ShardCard < Lucky::BaseComponent
  needs shard : Shard
  # Cards appear under an h1 on listings and under an h2 in homepage sections,
  # so the level is set by the caller rather than baked into the visual style.
  needs heading_level : Int32 = 2
  # Passed in, never resolved here. A card that counted its own dependents
  # would be an N+1 that grows with the length of the listing, so the action
  # counts the whole page in one query and hands cards the answer.
  needs dependent_count : ShardPopularity::DependentCounts

  def render
    article class: "shard-card" do
      div class: "shard-card-header" do
        tag "h#{@heading_level}", class: "shard-name" do
          a href: @shard.url_path do
            text @shard.name
          end
        end

        # Preload order is not guaranteed and released_at is not a real date on
        # any version except the indexed one, so this is chosen by semver. A
        # card and the page it links to must not name different latest versions.
        if version = VersionOrder.latest_version(@shard.shard_versions)
          span class: "version-number" do
            text version.version
          end
        end
      end

      # Two shards may share a name, so the card says which repository this one
      # is. Without it a listing of two "router" shards is unreadable.
      if slug = @shard.canonical_slug
        para class: "shard-identity" do
          text slug
        end
      end

      if description = @shard.description
        para class: "shard-description" do
          text description
        end
      end

      div class: "shard-meta" do
        # Stars are fetched from the host, so "not fetched yet" is a real
        # state and is rendered as one rather than hidden. Hiding it would
        # make an unindexed shard indistinguishable from a broken render, and
        # with the crawl only part way through the ecosystem that is the
        # common case here, not the edge case.
        span class: "shard-stars" do
          tag "i", class: "fa-solid fa-star icon", "aria-hidden": "true"

          if stars = @shard.github_stars
            text "#{stars} "
            span class: "visually-hidden" do
              text "stars"
            end
          else
            span class: "visually-hidden" do
              text "stars "
            end
            span class: "stat-unknown" do
              text "not indexed"
            end
          end
        end

        # Dependents are derived from our own dependency edges, so unlike
        # stars this can never be unknown: zero dependents is a measured fact.
        # There is no downloads figure because nothing is downloaded from this
        # registry, so that counter could only ever have read zero.
        #
        # Both figures, as one pair, because that is what they are. Direct is
        # who named this shard on purpose; the second number is every shard
        # that ends up carrying it, most of which inherited it from something
        # else. Printing only one makes a small deliberate following and a
        # large inherited one look like the same kind of popularity, and a
        # reader comparing two cards cannot tell which they are looking at.
        #
        # "with indirect", never "indirect": the second figure INCLUDES the
        # first, and a reader who took it for the indirect-only count would be
        # reading a number that is not on the page.
        #
        # The noun is hidden mid-phrase rather than appended, so the visible
        # text is the compact "2 direct, 4 with indirect" while assistive tech
        # is read "2 direct dependents, 4 with indirect". Appending it would
        # have said "4 with indirect dependents", which is the wrong number.
        span class: "shard-dependents" do
          tag "i", class: "fa-solid fa-diagram-project icon", "aria-hidden": "true"
          text "#{@dependent_count.direct} direct"
          span class: "visually-hidden" do
            text " dependents"
          end
          text ", #{@dependent_count.reach} with indirect"
        end

        # Straight to the API documentation, from any listing. Present whether
        # or not a build has happened, because the first arrival is what starts
        # one. Absent only for a row with no identity, which has no URL to
        # address documentation by.
        #
        # Before the license, which is pinned to the right of the row.
        if docs_url = CrystalShards::DocsSite.url_for?(@shard)
          a href: docs_url, class: "shard-docs-link" do
            tag "i", class: "fa-regular fa-file-lines icon", "aria-hidden": "true"
            text "Docs"
            span class: "visually-hidden" do
              text " for #{@shard.name}"
            end
          end
        end

        if license = @shard.license
          span class: "shard-license" do
            text license
          end
        end
      end
    end
  end
end
