require "../../spec_helper"

# The Crystal repository is indexed like any other shard, and following it down
# the ordinary path produces a page that can never work.
#
# Documenting the standard library needs its own entrypoint, its own
# CRYSTAL_PATH and a toolchain the shard sandbox does not carry. Reproduced
# against the real image: a plain `crystal docs` at the repository root loads
# the library twice and dies on `already initialized constant
# Array::SMALL_ARRAY_SIZE`, and the corrected invocation then needs llvm-config,
# which is absent. So every attempt through the shard path fails, and in
# production the most important package on the site showed BUILD FAILED.
#
# It is also a second identity for something already published under
# CORE_PACKAGE, which is the key the storage layout, the type linker and every
# core cross link use. These redirects keep one identity.
describe "the Crystal repository's URLs" do
  it "sends the repository to the standard library" do
    response = BrowserClient.exec(
      Docs::Repositories::Show.with(host: "github.com", owner: "crystal-lang", repo: "crystal")
    )

    response.status_code.should eq(301)
    response.headers["Location"].should eq(
      CrystalDocs::PackagePaths.package_path(CrystalDocs::CORE_PACKAGE)
    )
  end

  it "keeps the version when one was asked for" do
    response = BrowserClient.exec(
      Docs::Repositories::Version.with(
        host: "github.com", owner: "crystal-lang", repo: "crystal", version: "1.21.0"
      )
    )

    response.status_code.should eq(301)
    response.headers["Location"].should eq(
      CrystalDocs::PackagePaths.version_path(CrystalDocs::CORE_PACKAGE, "1.21.0")
    )
  end

  # A link into a specific core type has to land on that type, not on the front
  # of the library, or every cross link into the standard library loses its
  it "carries the type through" do
    response = BrowserClient.exec(
      Lucky::RouteHelper.new(:get, "/docs/_/github.com/crystal-lang/crystal/1.21.0/HTTP/Handler")
    )

    response.status_code.should eq(301)
    response.headers["Location"].should eq(
      CrystalDocs::PackagePaths.type_path(CrystalDocs::CORE_PACKAGE, "1.21.0", "HTTP/Handler")
    )
  end

  # The match is a constant and must not be a pattern. A repository that merely
  # looks like the compiler's is somebody else's shard, and redirecting it to
  # the standard library would serve one project's documentation under another
  # project's name.
  it "does not claim a lookalike repository" do
    StubRegistryPackages.new
      .publish("github.com/someone/crystal", "crystal-fork", ["1.0.0"])
      .install

    response = BrowserClient.exec(
      Docs::Repositories::Show.with(host: "github.com", owner: "someone", repo: "crystal")
    )

    response.headers["Location"]?.should_not eq(
      CrystalDocs::PackagePaths.package_path(CrystalDocs::CORE_PACKAGE)
    )
  end

  # The compiler's own shard.yml names it `crystal`, and a fork can keep the
  # name, so the registry holds two repositories under it. That used to make
  # every /docs/crystal/... URL answer with the "which crystal did you mean"
  # page, so every link from a shard's docs into the standard library, a type
  # such as HTTP::Server::Context, landed on a disambiguation page instead of
  # the type. The library is published under a constant key and is not one of
  # the repositories the registry is choosing between.
  describe "the standard library at its bare URLs while the registry holds two shards called crystal" do
    collision = -> {
      StubRegistryPackages.new
        .publish("github.com/crystal-lang/crystal", "crystal", ["1.21.0"])
        .publish("github.com/someone/crystal", "crystal", ["0.1.0"])
        .install
    }

    it "serves the library's own version page" do
      doc = DocFactory.create &.package_name(CrystalDocs::CORE_PACKAGE)
      DocVersionFactory.create &.doc_id(doc.id).version("1.21.0")
      collision.call
      StubDocsStorage.holding.install

      response = BrowserClient.exec(
        Docs::Version.with(package_name: CrystalDocs::CORE_PACKAGE, version: "1.21.0")
      )

      response.status_code.should eq(200)
      response.body.should_not contain("github.com/someone/crystal")
    end

    it "serves a standard library type" do
      doc = DocFactory.create &.package_name(CrystalDocs::CORE_PACKAGE)
      DocVersionFactory.create &.doc_id(doc.id).version("1.21.0").build_status("success")
      collision.call
      StubDocsStorage.holding(
        {
          repository_name: "crystal-lang/crystal",
          body:            "",
          program:         {
            full_name: "Top Level Namespace",
            name:      "Top Level Namespace",
            kind:      "module",
            types:     [{
              html_id:   "crystal/HTTP/Handler",
              path:      "HTTP/Handler.html",
              kind:      "module",
              full_name: "HTTP::Handler",
              name:      "Handler",
              types:     [] of String,
            }],
          },
        }.to_json
      ).install

      response = BrowserClient.exec(
        Lucky::RouteHelper.new(:get, "/docs/crystal/1.21.0/HTTP/Handler")
      )

      response.status_code.should eq(200)
      response.body.should_not contain("github.com/someone/crystal")
    end

    it "still hands the choice back for a name that is not the library" do
      StubRegistryPackages.new
        .publish("github.com/a/lsp", "lsp", ["1.0.0"])
        .publish("github.com/b/lsp", "lsp", ["1.0.0"])
        .install

      response = BrowserClient.exec(Lucky::RouteHelper.new(:get, "/docs/lsp"))

      response.body.should contain("github.com/a/lsp")
      response.body.should contain("github.com/b/lsp")
    end
  end
end
