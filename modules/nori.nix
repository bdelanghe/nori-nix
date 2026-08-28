{ config, lib, pkgs, ... }:

let
  cfg = config.programs.nori;
in
{
  # nori as a home-manager module. The module deliberately does NOT carry its
  # own nixpkgs: `package` defaults to `pkgs.callPackage ../pkgs/nori.nix {}`,
  # so the derivation is built with the CONSUMING configuration's nixpkgs.
  # Adding this flake to a config therefore costs no lock churn and cannot drag
  # a second nixpkgs into the closure. (The flake does declare a nixpkgs input,
  # but only its `packages` and `checks` outputs use it — see flake.nix.)
  options.programs.nori = {
    enable = lib.mkEnableOption "nori, the multi-provider agent CLI";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/nori.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../pkgs/nori.nix { }";
      description = ''
        The nori package to install.

        Override this to track a different release without forking the repo —
        the package function takes `version` and `sources` arguments:

        ```nix
        programs.nori.package = pkgs.callPackage "''${nori-nix}/pkgs/nori.nix" {
          version = "0.28.0-next.12";
          sources.aarch64-darwin = {
            arch = "darwin-arm64";
            hash = "sha256-...";
          };
        };
        ```
      '';
    };

    settings = lib.mkOption {
      type = lib.types.nullOr lib.types.lines;
      default = null;
      example = lib.literalExpression ''
        '''
          [[agents]]
          name = "Mistral Vibe"
          slug = "vibe-acp"

          [agents.distribution.local]
          command = "vibe-acp"
        '''
      '';
      description = ''
        Contents of `~/.nori/cli/config.toml`, where nori's custom ACP agent
        registrations live.

        Left `null` by default, which is not the same as writing an empty file:
        nori manages this path itself at runtime (it is where `/agent` and the
        login flows persist state), so declaring it hands the whole file to Nix
        and makes it read-only. Only set this if you want the agent list to be
        declarative, and expect nori's own writes to that file to start
        failing.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    # TOML rather than a structured `settings` attrset on purpose: nori's
    # config uses `[[agents]]` array-of-tables with nested
    # `[agents.distribution.local]`, and the shape is not documented as stable.
    # Lines in, file out — no schema to drift.
    home.file.".nori/cli/config.toml" = lib.mkIf (cfg.settings != null) {
      text = cfg.settings;
    };
  };
}
