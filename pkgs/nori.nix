{
  lib,
  stdenvNoCC,
  fetchurl,
  version ? "0.28.0",
  sources ? {
    aarch64-darwin = {
      arch = "darwin-arm64";
      hash = "sha256-J8oj2tKtYcEU2EgJLuAAeCxCb18uWau2Pl3Ba9Kry+k=";
    };
  },
}:

# nori — tilework-tech's multi-provider agent CLI: one TUI over Claude Code,
# Codex, Gemini, or any agent speaking the Agent Client Protocol.
#
# THIS FETCHES THE OFFICIAL RELEASE BINARY. IT DOES NOT BUILD FROM SOURCE, AND
# THAT IS DELIBERATE.
#
# Upstream ships its own flake whose `packages.default` is a rustPlatform build
# of the ./nori-rs workspace, and that is the obvious thing to consume. It does
# not evaluate. Against its OWN pinned nixpkgs (554be64):
#
#     error: A hash was specified for crossterm-0.28.1, but there is no
#     corresponding git dependency
#
# nori-rs/default.nix carries a stale `cargoLock.outputHashes` entry for a
# crate that has since moved back to crates.io. Consuming that flake would mean
# maintaining a hand-fixed outputHashes for a ~35-crate Codex-fork workspace on
# every version bump, and paying a long from-source Rust build, for a tool that
# publishes signed release binaries. If upstream fixes their derivation this
# package should be revisited — until then, a hash-pinned fetchurl is both
# smaller and more honest than a fork.
#
# To bump: change `version`, then for each arch
#     nix store prefetch-file --json <url> | jq -r .hash
# and paste the SRI hashes into `sources`. Upstream publishes a stream of
# `X.Y.Z-next.N` prereleases between stable tags; the default pins a STABLE
# release (`prerelease: false` on the GitHub release). Override `version` and
# `sources` via callPackage to track the prerelease stream instead.

let
  source =
    sources.${stdenvNoCC.hostPlatform.system} or (throw ''
      nori: no release binary pinned for ${stdenvNoCC.hostPlatform.system}.

      Only aarch64-darwin is pinned, because it is the only system this package
      has been built and run on. Upstream also publishes darwin-x86_64,
      linux-arm64 and linux-x86_64 assets; pass `sources` to callPackage to add
      one. Two caveats before you do:

        * x86_64-darwin — nixpkgs 26.11 has DROPPED this platform outright
          ("Nixpkgs 26.11 has dropped support for x86_64-darwin"), so
          legacyPackages.x86_64-darwin throws on evaluation. A hash alone would
          not make it work; you also need a nixpkgs that still has the
          platform, such as the 26.05-darwin branch.

        * linux-* — those binaries are dynamically linked against glibc, unlike
          the darwin ones which need no patching at all, so add
          `autoPatchelfHook` to nativeBuildInputs as well.
    '');
in
stdenvNoCC.mkDerivation {
  pname = "nori";
  inherit version;

  src = fetchurl {
    url = "https://github.com/tilework-tech/nori-cli/releases/download/nori-v${version}/nori-${version}-${source.arch}.tar.gz";
    inherit (source) hash;
  };

  # The tarball is ./nori/nori — a directory holding the single binary.
  sourceRoot = "nori";

  # LOAD-BEARING. The binary arrives adhoc/linker-signed — `codesign -dv`
  # reports `flags=0x20002(adhoc,linker-signed)`. Nix's fixup phase would strip
  # it, which rewrites the Mach-O and invalidates that signature, and on
  # aarch64-darwin the kernel then refuses to exec it. The failure mode is
  # nasty: `nix build` succeeds, and the binary dies with `Killed: 9` at
  # runtime. Do not remove this without checking `codesign -dv` on the output
  # AND actually running it.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 nori "$out/bin/nori"
    runHook postInstall
  '';

  # A prebuilt binary can still answer for itself. This is the check that would
  # have caught a stripped, signature-invalidated build.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    echo "nori: $("$out/bin/nori" --version)"
    "$out/bin/nori" --version | grep -q "${version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "One CLI for any agent — Claude, Codex, Gemini, or any ACP-compatible agent";
    longDescription = ''
      Nori is a local AI coding agent that lets you switch between Claude,
      Codex, Gemini, or any agent speaking the Agent Client Protocol, from a
      single native TUI. Each provider authenticates separately and reuses an
      existing session from that provider's own CLI where one exists.

      This package installs the official prebuilt release binary rather than
      building the Rust workspace from source; see the comment at the top of
      pkgs/nori.nix for why.
    '';
    homepage = "https://github.com/tilework-tech/nori-cli";
    changelog = "https://github.com/tilework-tech/nori-cli/releases/tag/nori-v${version}";
    license = lib.licenses.asl20;
    platforms = lib.attrNames sources;
    mainProgram = "nori";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
