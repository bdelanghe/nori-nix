# nori-nix

[nori](https://github.com/tilework-tech/nori-cli) — tilework-tech's
multi-provider agent CLI — as a pinned release binary and a home-manager
module.

One TUI over Claude Code, Codex, Gemini, or any agent that speaks the
[Agent Client Protocol](https://github.com/agentclientprotocol/agent-client-protocol).

Extracted 2026-08-28 from `bdelanghe/home`'s `programs/nori.nix`, where it was
an inline derivation in a single-consumer config.

## Use

```nix
{
  inputs.nori-nix = {
    url = "github:bdelanghe/nori-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # ... in the home-manager configuration:
  modules = [ nori-nix.homeManagerModules.default ];
}
```

```nix
programs.nori.enable = true;
```

Or without home-manager at all:

```console
$ nix run github:bdelanghe/nori-nix
```

## Options

| Option | Type | Default |
| --- | --- | --- |
| `programs.nori.enable` | bool | `false` |
| `programs.nori.package` | package | `pkgs.callPackage ./pkgs/nori.nix { }` |
| `programs.nori.settings` | null or lines | `null` |

`settings` writes `~/.nori/cli/config.toml`, where custom ACP agent
registrations live. It defaults to `null`, and that is not the same as an empty
file: nori manages that path itself at runtime — it is where `/agent` and the
provider login flows persist state — so declaring it hands the file to Nix and
makes it read-only. Set it only if you want the agent list declarative, and
expect nori's own writes there to start failing.

## This installs the release binary, not a source build

Upstream ships its own flake whose `packages.default` is a `rustPlatform` build
of the `./nori-rs` workspace, and that is the obvious thing to consume. **It
does not evaluate.** Against its own pinned nixpkgs (`554be64`):

```
error: A hash was specified for crossterm-0.28.1, but there is no
corresponding git dependency
```

`nori-rs/default.nix` carries a stale `cargoLock.outputHashes` entry for a
crate that has since moved back to crates.io. Consuming that flake would mean
maintaining a hand-fixed `outputHashes` for a ~35-crate Codex-fork workspace on
every version bump, and paying a long from-source Rust build, for a tool that
publishes signed release binaries on every tag.

So this fetches the official tarball, pinned by SRI hash. No `curl | bash`, no
fork. If upstream fixes their derivation, this package should be revisited.

### `dontStrip` is load-bearing

The release binaries arrive adhoc/linker-signed:

```console
$ codesign -dv nori
CodeDirectory v=20400 ... flags=0x20002(adhoc,linker-signed)
Signature=adhoc
```

Nix's fixup phase would strip the Mach-O, which invalidates that signature, and
on aarch64-darwin the kernel then refuses to exec it. The failure mode is
nasty — `nix build` succeeds and the binary dies with `Killed: 9` at runtime —
so the package sets `dontStrip = true` and backs it with an
`installCheckPhase` that actually runs `nori --version`. `nix flake check`
therefore catches it; a plain build would not.

`otool -L` on the darwin binaries shows only `/usr/lib` and system frameworks,
so no `install_name_tool` fixups are needed and nothing re-signs.

## Platforms

`aarch64-darwin`, and only that. It is the one system this package has been
built and run on, and the repo does not advertise any other.

Upstream publishes three more assets. Neither is pinned, for different reasons:

- **`darwin-x86_64`** — nixpkgs 26.11 has **dropped** the platform, so
  `legacyPackages.x86_64-darwin` throws during evaluation. A hash alone would
  not help; you would also need a nixpkgs that still carries the platform, such
  as the `26.05-darwin` branch. (An earlier revision of this repo listed
  `x86_64-darwin` in `systems`; `nix flake check` quietly reported it as an
  "incompatible system" and skipped it, which looked like coverage and was a
  dead entry.)
- **`linux-arm64` / `linux-x86_64`** — unlike the darwin binaries, these are
  dynamically linked against glibc, so they need `autoPatchelfHook` on top of a
  pinned hash.

`pkgs/nori.nix` throws a message covering both cases. Pass `sources` to
`callPackage` to add a platform.

## Bumping the version

```console
$ nix store prefetch-file --json \
    https://github.com/tilework-tech/nori-cli/releases/download/nori-vX.Y.Z/nori-X.Y.Z-darwin-arm64.tar.gz \
    | jq -r .hash
```

Paste the SRI hashes into `sources` in `pkgs/nori.nix` and update `version`.

The default pins a **stable** release — `prerelease: false` on the GitHub
release. Upstream publishes a busy stream of `X.Y.Z-next.N` prereleases between
stable tags, and they are often weeks ahead. To track those without forking,
override the package's arguments:

```nix
programs.nori.package = pkgs.callPackage "${nori-nix}/pkgs/nori.nix" {
  version = "0.28.0-next.12";
  sources.aarch64-darwin = {
    arch = "darwin-arm64";
    hash = "sha256-...";
  };
};
```

## Related

- [`tilework-tech/nori-cli`](https://github.com/tilework-tech/nori-cli) — upstream.
- `bdelanghe/home` — consumes this module.
- `bdelanghe/ghostty-nix` — same extraction shape, for Ghostty's configuration.
