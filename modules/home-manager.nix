{ config, lib, pkgs, ... }:

let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.programs.capi;
in
{
  options.programs.capi = {
    enable = mkEnableOption "capi, the localhost application routing CLI";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ../package/capi.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ../package/capi.nix { }";
      description = "The capi package to install.";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
