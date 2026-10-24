require "../spec_helper"

# Wires up "depender declares a dependency on target", at one version.
# Top level because Crystal cannot declare a def inside a describe block.
def declare_dependency(depender : Shard, target : Shard, version : String = "1.0.0")
  shard_version = ShardVersionFactory.create &.shard_id(depender.id).version(version)
  DependencyFactory.create &.shard_version_id(shard_version.id).dependent_shard_id(target.id)
  shard_version
end

# The two rules every dependents query has to honour, and the reason each
# exists, are spelled out in src/queries/shard_popularity.cr. These specs pin
# both, because getting either wrong produces a plausible-looking number rather
# than an error.
describe ShardPopularity do
  describe ".dependent_count" do
    it "counts other shards that depend on this one" do
      target = ShardFactory.create &.name("target")
      declare_dependency(ShardFactory.create(&.name("a")), target)
      declare_dependency(ShardFactory.create(&.name("b")), target)

      counts = ShardPopularity.dependent_count(target.id)

      counts.direct.should eq(2)
      # Nothing depends on a or b, so there is nothing to inherit.
      counts.reach.should eq(2)
    end

    it "counts a depender once however many releases declare the dependency" do
      # UpdateDependenciesWorker writes one edge per version, so a project with
      # eight releases would be eight dependents without DISTINCT.
      target = ShardFactory.create &.name("target")
      depender = ShardFactory.create &.name("depender")

      declare_dependency(depender, target, "1.0.0")
      declare_dependency(depender, target, "2.0.0")
      declare_dependency(depender, target, "3.0.0")

      counts = ShardPopularity.dependent_count(target.id)

      counts.direct.should eq(1)
      counts.reach.should eq(1)
    end

    it "does not count a shard depending on itself" do
      # Declaring yourself as a development_dependency is a common
      # self-hosting pattern and is not a dependent.
      target = ShardFactory.create &.name("self-hosting")
      declare_dependency(target, target)

      ShardPopularity.dependent_count(target.id).should eq(ShardPopularity::DependentCounts::NONE)
    end

    it "ignores dependency rows that resolved to no shard" do
      # A requirement on something we cannot identify is recorded with a null
      # dependent_shard_id. It is a real requirement but not a dependent edge.
      target = ShardFactory.create &.name("target")
      orphan_version = ShardVersionFactory.create &.shard_id(ShardFactory.create(&.name("x")).id)
      DependencyFactory.create &.shard_version_id(orphan_version.id).name("unknown-thing")

      ShardPopularity.dependent_count(target.id).should eq(ShardPopularity::DependentCounts::NONE)
    end

    it "is zero for a shard nothing depends on" do
      lonely = ShardFactory.create &.name("lonely")

      ShardPopularity.dependent_count(lonely.id).should eq(ShardPopularity::DependentCounts::NONE)
    end

    it "counts the whole chain as reach for the shard at the bottom" do
      # app -> framework -> router -> radix. Only router names radix, so direct
      # is 1, and three projects stop building if it breaks.
      radix = ShardFactory.create &.name("radix")
      router = ShardFactory.create &.name("router")
      framework = ShardFactory.create &.name("framework")
      app = ShardFactory.create &.name("app")

      declare_dependency(router, radix)
      declare_dependency(framework, router)
      declare_dependency(app, framework)

      counts = ShardPopularity.dependent_count(radix.id)

      counts.direct.should eq(1)
      counts.reach.should eq(3)

      # Reach is measured from where you stand, not globally: the walk goes up
      # the chain from each shard, and stops at the top.
      ShardPopularity.dependent_count(router.id).reach.should eq(2)
      ShardPopularity.dependent_count(framework.id).reach.should eq(1)
      ShardPopularity.dependent_count(app.id).reach.should eq(0)
    end

    it "counts a shard reachable by two paths once" do
      # A diamond. `app` reaches `core` through both `left` and `right` and is
      # one dependent, not two: depth is not multiplicity.
      core = ShardFactory.create &.name("core")
      left = ShardFactory.create &.name("left")
      right = ShardFactory.create &.name("right")
      app = ShardFactory.create &.name("app")

      declare_dependency(left, core)
      declare_dependency(right, core)
      declare_dependency(app, left, "1.0.0")
      declare_dependency(app, right, "2.0.0")

      counts = ShardPopularity.dependent_count(core.id)

      counts.direct.should eq(2)
      # left, right and app. Not four.
      counts.reach.should eq(3)
    end

    it "terminates on a cycle and leaves the shard out of its own reach" do
      # a depends on b, b on c, c back on a. A walk with no cycle rule never
      # returns from this; one that returns by luck counts the shard it started
      # from as its own dependent.
      a = ShardFactory.create &.name("a")
      b = ShardFactory.create &.name("b")
      c = ShardFactory.create &.name("c")

      declare_dependency(a, b)
      declare_dependency(b, c)
      declare_dependency(c, a)

      # For every shard in the cycle the other two depend on it and it does not
      # depend on itself, so reach is 2 and never 3.
      [a, b, c].each do |shard|
        counts = ShardPopularity.dependent_count(shard.id)

        counts.direct.should eq(1)
        counts.reach.should eq(2)
      end
    end

    it "does not readmit the shard as reach through a two-cycle" do
      # The everyday shape: a library dev_depends on its own test helper and
      # the helper depends on the library. Direct has always excluded the
      # self-edge, and walking around a cycle must not reintroduce it.
      library = ShardFactory.create &.name("library")
      helper = ShardFactory.create &.name("helper")

      declare_dependency(library, helper)
      declare_dependency(helper, library)

      ShardPopularity.dependent_count(library.id).should eq(ShardPopularity::DependentCounts.new(1, 1))
      ShardPopularity.dependent_count(helper.id).should eq(ShardPopularity::DependentCounts.new(1, 1))
    end

    it "gives an unresolved dependency no weight in either count" do
      target = ShardFactory.create &.name("target")
      declare_dependency(ShardFactory.create(&.name("bridge")), target)

      # Two shards each requiring something the registry has never discovered,
      # so both rows carry a null dependent_shard_id. A walk that let nulls
      # into the frontier would match them to each other and invent a
      # dependency neither shard declared.
      ["stranger-a", "stranger-b"].each do |name|
        version = ShardVersionFactory.create &.shard_id(ShardFactory.create(&.name(name)).id)
        DependencyFactory.create &.shard_version_id(version.id).name("never-indexed")
      end

      ShardPopularity.dependent_count(target.id).should eq(ShardPopularity::DependentCounts.new(1, 1))
    end
  end

  describe ".dependent_counts" do
    it "answers for every id asked about, including shards with none" do
      popular = ShardFactory.create &.name("popular")
      ignored = ShardFactory.create &.name("ignored")
      declare_dependency(ShardFactory.create(&.name("a")), popular)

      counts = ShardPopularity.dependent_counts([popular.id, ignored.id])

      counts[popular.id].should eq(ShardPopularity::DependentCounts.new(1, 1))
      # Present and zero, not missing. Cards index this hash directly.
      counts[ignored.id].should eq(ShardPopularity::DependentCounts::NONE)
    end

    it "agrees with the single-shard count under the same graph" do
      target = ShardFactory.create &.name("target")
      depender = ShardFactory.create &.name("depender")
      declare_dependency(depender, target, "1.0.0")
      declare_dependency(depender, target, "2.0.0")
      declare_dependency(ShardFactory.create(&.name("b")), target)
      declare_dependency(target, target)

      bulk = ShardPopularity.dependent_counts([target.id])

      bulk[target.id].should eq(ShardPopularity.dependent_count(target.id))
      bulk[target.id].should eq(ShardPopularity::DependentCounts.new(2, 2))
    end

    it "keeps each root's reachable set separate in the one walk" do
      # The batch query is multi-source: every row carries the root it belongs
      # to. Losing that column would pool the whole page's dependents together
      # and give every card the same inflated figure.
      radix = ShardFactory.create &.name("radix")
      router = ShardFactory.create &.name("router")
      app = ShardFactory.create &.name("app")
      unrelated = ShardFactory.create &.name("unrelated")

      declare_dependency(router, radix)
      declare_dependency(app, router)

      counts = ShardPopularity.dependent_counts([radix.id, router.id, app.id, unrelated.id])

      counts[radix.id].should eq(ShardPopularity::DependentCounts.new(1, 2))
      counts[router.id].should eq(ShardPopularity::DependentCounts.new(1, 1))
      counts[app.id].should eq(ShardPopularity::DependentCounts::NONE)
      counts[unrelated.id].should eq(ShardPopularity::DependentCounts::NONE)
    end

    it "terminates on a cycle in the batch walk as well" do
      a = ShardFactory.create &.name("a")
      b = ShardFactory.create &.name("b")
      declare_dependency(a, b)
      declare_dependency(b, a)

      counts = ShardPopularity.dependent_counts([a.id, b.id])

      counts[a.id].should eq(ShardPopularity::DependentCounts.new(1, 1))
      counts[b.id].should eq(ShardPopularity::DependentCounts.new(1, 1))
    end

    it "returns an empty hash for no ids rather than querying" do
      ShardPopularity.dependent_counts([] of Int64).should be_empty
    end
  end

  describe ".dependent_ids" do
    it "returns each depending shard once, newest release first" do
      target = ShardFactory.create &.name("target")
      older = ShardFactory.create &.name("older")
      newer = ShardFactory.create &.name("newer")

      older_version = ShardVersionFactory.create &.shard_id(older.id)
        .released_at(Time.utc(2024, 1, 1))
      DependencyFactory.create &.shard_version_id(older_version.id).dependent_shard_id(target.id)

      newer_version = ShardVersionFactory.create &.shard_id(newer.id)
        .released_at(Time.utc(2025, 6, 1))
      DependencyFactory.create &.shard_version_id(newer_version.id).dependent_shard_id(target.id)

      ShardPopularity.dependent_ids(target.id).should eq([newer.id, older.id])
    end

    it "excludes the shard itself, matching dependent_count" do
      target = ShardFactory.create &.name("target")
      declare_dependency(target, target)

      # dependent_ids names the direct dependents, which is the set the sidebar
      # lists, so it has to agree with the direct half of the pair.
      ShardPopularity.dependent_ids(target.id).should be_empty
      ShardPopularity.dependent_count(target.id).direct.should eq(0)
    end

    it "honours the limit" do
      target = ShardFactory.create &.name("target")
      3.times { |i| declare_dependency(ShardFactory.create(&.name("d#{i}")), target) }

      ShardPopularity.dependent_ids(target.id, limit: 2).size.should eq(2)
    end
  end

  describe ".star_totals" do
    it "reports zero coverage when no shard has been fetched" do
      # This is the case the homepage must not render as "0 stars". Coverage
      # zero means unmeasured, and the page says so instead of printing a
      # number that reads as a verdict.
      ShardFactory.create &.name("unfetched")

      counted, summed = ShardPopularity.star_totals

      counted.should eq(0)
      summed.should eq(0)
    end

    it "separates coverage from the sum" do
      ShardFactory.create &.name("measured-zero").github_stars(0)
      ShardFactory.create &.name("measured-many").github_stars(40)
      ShardFactory.create &.name("unfetched")

      counted, summed = ShardPopularity.star_totals

      # Two shards measured, one of them genuinely at zero stars.
      counted.should eq(2)
      summed.should eq(40)
    end
  end

  describe ".dependency_link_total" do
    it "counts a shard pair once however many versions declare it" do
      target = ShardFactory.create &.name("target")
      depender = ShardFactory.create &.name("depender")
      declare_dependency(depender, target, "1.0.0")
      declare_dependency(depender, target, "2.0.0")

      ShardPopularity.dependency_link_total.should eq(1)
    end

    it "counts distinct pairs and skips self-references" do
      target = ShardFactory.create &.name("target")
      second = ShardFactory.create &.name("second")
      declare_dependency(ShardFactory.create(&.name("a")), target)
      declare_dependency(ShardFactory.create(&.name("b")), target)
      # Distinct versions: (shard_id, version) is unique, and target declares
      # two dependencies of its own, one of which is the self-reference.
      declare_dependency(target, second, "1.0.0")
      declare_dependency(target, target, "2.0.0")

      ShardPopularity.dependency_link_total.should eq(3)
    end

    it "is zero on an empty graph" do
      ShardFactory.create &.name("alone")

      ShardPopularity.dependency_link_total.should eq(0)
    end
  end
end
