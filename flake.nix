{
  description = "nori — the multi-provider agent CLI, as a pinned release binary and a home-manager module";

  # One input, and only for the flake's OWN outputs. `packages` and `checks`
  # exist so this repo can build and test itself — `nix build`, `nix run`, CI —
  # and those need a nixpkgs of their own.
  #
  # The home-manager module does NOT use it: `programs.nori.package` defaults to
  # `pkgs.callPackage ../pkgs/nori.nix { }`, resolved against the CONSUMING
  # configuration's nixpkgs. So a consumer that sets
  #
  #     inputs.nori-nix.inputs.nixpkgs.follows = "nixpkgs";
  #
  # gets exactly one nixpkgs in its closure, and one that never diverges from
  # its own. Even without the `follows` the module is unaffected — only this
  # flake's own build outputs would use the pinned one.
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      # Darwin only. Upstream ships Linux assets too, but they are dynamically
      # linked against glibc and would need autoPatchelfHook; pinning a hash
      # for a binary that has never been run here would be a claim this repo
      # cannot back. pkgs/nori.nix throws a message explaining how to add one.
      systems = [ "aarch64-darwin" "x86_64-darwin" ];
      forAllSystems =
        f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      homeManagerModules.default = import ./modules/nori.nix;
      homeManagerModules.nori = import ./modules/nori.nix;

      overlays.default = final: _prev: {
        nori = final.callPackage ./pkgs/nori.nix { };
      };

      packages = forAllSystems (pkgs: {
        nori = pkgs.callPackage ./pkgs/nori.nix { };
        default = pkgs.callPackage ./pkgs/nori.nix { };
      });

      # The package's own installCheckPhase runs the binary and greps its
      # --version, so `nix flake check` catches the failure mode that a plain
      # build cannot: a stripped Mach-O whose adhoc signature no longer
      # validates builds fine and then dies with `Killed: 9`.
      checks = forAllSystems (pkgs: {
        nori = pkgs.callPackage ./pkgs/nori.nix { };
      });
    };
}
