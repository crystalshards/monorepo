# A registry with a scripted answer.
#
# The real reader is hand written SQL against a database another app owns, so
# examples about what a URL means script the answers here rather than planting
# rows in crystalshards' schema. That also keeps this suite from depending on
# another app's migrations having been run, and from reading a database a
# concurrent crystalshards run is truncating between examples.
class StubRegistryPackages < CrystalDocs::RegistryPackages
  alias Package = CrystalDocs::RegistryPackages::Package
  alias Release = CrystalDocs::RegistryPackages::Release
  alias Lookup = CrystalDocs::RegistryPackages::Lookup
  alias Listing = CrystalDocs::RegistryPackages::Listing
  alias Catalogue = CrystalDocs::RegistryPackages::Catalogue
  alias Suggestion = CrystalDocs::RegistryPackages::Suggestion
  alias Declaration = CrystalDocs::RegistryPackages::Declaration
  alias ResolvedDependency = CrystalDocs::RegistryPackages::ResolvedDependency

  getter packages : Hash(String, Package)
  getter releases : Hash(String, Array(Release))

  # What each published version declares, keyed "<package key>/<version>".
  #
  # Scripted already resolved, because resolving a requirement against a
  # release list is `RegistryPackages.best_version`, which is a pure function
  # and is tested as one. Reproducing it here would let a cascade example pass
  # against a stub that resolves differently from the query it stands in for.
  getter declarations : Hash(String, Declaration)

  # GitHub stars and dependent counts per package key, which only the search
  # orders read. Kept beside the packages rather than on `Package`, because
  # the real lookup does not select either.
  getter stars : Hash(String, Int32) = {} of String => Int32
  getter dependents : Hash(String, Int32) = {} of String => Int32
  getter forks : Hash(String, Int32) = {} of String => Int32

  # Whether the registry answers at all. False is the "no registry configured,
  # or it could not be reached" case, which is a different answer from "no such
  # package" and the routes treat it differently.
  property? reachable : Bool

  def initialize(
    @packages : Hash(String, Package) = {} of String => Package,
    @releases : Hash(String, Array(Release)) = {} of String => Array(Release),
    @declarations : Hash(String, Declaration) = {} of String => Declaration,
    @reachable : Bool = true,
  )
  end

  # Nothing declared is the answer for a version this registry has never heard
  # of, which is also what the real reader answers for one, so an example that
  # scripts no declaration is exercising a real state rather than a gap in the
  # stub.
  def declaration(package_key : String, version : String) : Declaration
    return Declaration.none unless reachable?

    @declarations["#{package_key}/#{version}"]? || Declaration.none
  end

  def find(slug : String) : Lookup
    return Lookup.unavailable unless reachable?

    if package = @packages[slug]?
      Lookup.found(package)
    else
      Lookup.absent
    end
  end

  def slugs_for(name : String) : Array(String)
    return [] of String unless reachable?

    @packages.values.select { |package| package.name == name }.map(&.slug).sort!
  end

  def releases(slug : String) : Array(Release)
    return [] of Release unless reachable?

    @releases[slug]? || [] of Release
  end

  # The browse catalogue, answered from the same scripted packages.
  #
  # Overridden rather than inherited, and that is load bearing. The real
  # reader would consult `RegistryDatabase`, which in this suite is either
  # unconfigured, making every browse example assert against the outage page,
  # or configured, making them read a database another app owns and truncates.
  # Neither tests this app's listing.
  #
  # Ordering, the search arm and the offset window are reproduced here because
  # they are what the examples are about. They mirror `CATALOGUE_SQL`:
  # match relevance first, then documented packages, then name ascending with
  # a stable tiebreaker, matching on slug, name or description.
  #
  # The documented arm has to be mirrored too. Without it this stub would
  # order by name alone, and the examples that assert a documented package
  # leads the page would pass against a stub that cannot express the thing
  # they are testing.
  def catalogue(term : String?, limit : Int32, offset : Int32, documented : Array(String) = [] of String) : Catalogue
    return Catalogue.unavailable unless reachable?

    matched = @packages.values.select { |package| matches?(package, term) }
      .sort_by { |package| {relevance(package, term), documented.includes?(package.slug) ? 0 : 1, popularity(package, term), package.name, package.slug} }

    listings = matched[offset, limit]? || [] of Package

    Catalogue.answered(
      listings.map do |package|
        Listing.new(
          slug: package.slug,
          name: package.name,
          description: package.description,
          repository_url: package.repository_url,
          latest_version: latest_version_for(package.slug),
        )
      end,
      matched.size.to_i64
    )
  end

  # Overridden for the same reason as `catalogue`: inherited, it would consult
  # `RegistryDatabase` and answer nil in this suite, so the landing page would
  # print no package count in every example and nothing would be asserting on
  # the number this change exists to correct.
  def total_packages : Int64?
    return nil unless reachable?

    @packages.size.to_i64
  end

  # The typeahead, answered from the same scripted packages and overridden for
  # the same reason `catalogue` is: inherited, it would query `RegistryDatabase`
  # and answer from a database another app owns and truncates.
  #
  # Prefix matching, name or slug, alphabetical, capped by the limit. Those are
  # the four things `SUGGEST_SQL` does and the four things the examples are
  # about, so the stub has to do all of them or an example asserting a prefix
  # would pass against a stub that matches anywhere.
  def suggest(term : String, limit : Int32) : Array(Suggestion)
    return [] of Suggestion unless reachable?

    needle = term.strip.downcase
    return [] of Suggestion if needle.empty?

    @packages.values
      .select do |package|
        package.name.downcase.starts_with?(needle) ||
          package.slug.downcase.starts_with?(needle)
      end
      .sort_by do |package|
        name = package.name.downcase
        rank = name == needle ? 0 : (name.starts_with?(needle) ? 1 : 2)
        {rank, popularity(package, needle), package.name, package.slug}
      end
      .first(limit)
      .map do |package|
        Suggestion.new(slug: package.slug, name: package.name, stars: @stars[package.slug]?, forks: @forks[package.slug]?)
      end
  end

  private def matches?(package : Package, term : String?) : Bool
    return true unless term

    stripped = term.strip
    return true if stripped.empty?

    needle = stripped.downcase

    package.name.downcase.includes?(needle) ||
      package.slug.downcase.includes?(needle) ||
      !!package.description.try(&.downcase.includes?(needle))
  end

  # The `relevance` column of `CATALOGUE_SQL`: exact name, name prefix, name
  # contains, slug contains, anything else. Every row ranks 0 with no term.
  private def relevance(package : Package, term : String?) : Int32
    needle = term.try(&.strip.downcase)
    return 0 if needle.nil? || needle.empty?

    name = package.name.downcase

    if name == needle
      0
    elsif name.starts_with?(needle)
      1
    elsif name.includes?(needle)
      2
    elsif package.slug.downcase.includes?(needle)
      3
    else
      4
    end
  end

  # The `dependents` and `popularity` columns of `CATALOGUE_SQL`, negated so an
  # ascending sort reads most depended on first, then most starred. Every row
  # scores {0, 0} when browsing.
  private def popularity(package : Package, term : String?) : Tuple(Int32, Int32)
    needle = term.try(&.strip)
    return {0, 0} if needle.nil? || needle.empty?

    {-(@dependents[package.slug]? || 0), -(@stars[package.slug]? || 0)}
  end

  # Stands in for `shards.latest_version`, which the registry writes when it
  # indexes a shard.
  #
  # Resolved with `default_release` rather than by taking the last one
  # published, so the stub answers by precedence exactly as the repository
  # route does when it decides where the card's link lands. Taking insertion
  # order would let an example script releases out of order and assert a
  # badge the real site would never show.
  private def latest_version_for(slug : String) : String?
    releases = @releases[slug]? || [] of Release

    CrystalDocs::RegistryPackages.default_release(releases).try(&.version)
  end

  # Registers a repository, and optionally its releases. Versions are given as
  # strings because precedence is the interesting part and publication dates
  # are not; each gets a distinct timestamp so ordering is still observable.
  #
  # `indexed` defaults true because almost every spec here is about a
  # repository the registry has already read. Pass false for the state that
  # produced the bug: discovered, not yet read, so an empty release list is a
  # gap in our database rather than a fact about the repository.
  def publish(
    slug : String,
    name : String,
    versions : Array(String) = [] of String,
    yanked : Array(String) = [] of String,
    description : String? = nil,
    indexed : Bool = true,
    # Keyed by version string rather than positional, because most examples
    # do not care which commit a release names and defaulting to empty
    # keeps every one of them unchanged.
    commit_shas : Hash(String, String) = {} of String => String,
    stars : Int32? = nil,
    dependents : Int32? = nil,
    forks : Int32? = nil,
  ) : StubRegistryPackages
    @stars[slug] = stars if stars
    @dependents[slug] = dependents if dependents
    @forks[slug] = forks if forks

    @packages[slug] = Package.new(
      slug: slug,
      name: name,
      description: description,
      repository_url: "https://#{slug}",
      indexed_at: indexed ? Time.utc(2024, 1, 1) : nil,
    )

    @releases[slug] = versions.map_with_index do |version, index|
      Release.new(version, Time.utc(2024, 1, 1) + index.days, yanked.includes?(version), commit_shas[version]?)
    end

    self
  end

  # Records what one published version declares: the Crystal requirement it
  # copied out of shard.yml, and the dependencies the registry could resolve,
  # each already narrowed to the release the requirement admits.
  #
  # Dependencies are given as key => version rather than key => requirement,
  # matching `Declaration`, which carries releases and not requirements
  # because a requirement cannot be built.
  def declares(
    key : String,
    version : String,
    crystal : String? = nil,
    dependencies : Hash(String, String) = {} of String => String,
  ) : StubRegistryPackages
    @declarations["#{key}/#{version}"] = Declaration.new(
      crystal_requirement: crystal,
      dependencies: dependencies.map { |name, resolved| ResolvedDependency.new(name, resolved) }
    )

    self
  end

  def install : StubRegistryPackages
    registry = self
    CrystalDocs::RegistryPackages.provider = -> { registry.as(CrystalDocs::RegistryPackages) }
    self
  end

  def self.install : StubRegistryPackages
    new.install
  end
end

# Every example gets a registry that knows nothing, whether or not it asked for
# one.
#
# Without this the real reader runs, which means every bare-name URL in the
# suite queries a database another app owns. That is a dependency on
# crystalshards' migrations having been applied to answer a question about this
# app's routes, and it makes the suite's result depend on whatever a concurrent
# run in that app is doing to its own test database.
Spec.before_each do
  StubRegistryPackages.install
end

Spec.after_each do
  CrystalDocs::RegistryPackages.provider = nil
end
