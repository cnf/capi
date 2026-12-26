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
  options.services.capi.apps = lib.mkOption {
    default = {};
    description = "Applications to register with capi.";
    type = lib.types.attrsOf (lib.types.submodule {
      options = {
        port = lib.mkOption {
          type = lib.types.nullOr lib.types.port;
          default = null;
          description = "Local TCP port.";
        };

        socket = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Unix socket path.";
        };
      };
    });
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    systemd.user.services =
      lib.mapAttrs (name: app:
      let
        upstream =
          if app.port != null then
            toString app.port
          else
            "unix//${app.socket}";
      in
      {
        Service = {
          ExecStartPost = lib.mkAfter [
            "+${cfg.package}/bin/capi add ${name} ${upstream}"
          ];

          ExecStopPost = lib.mkAfter [
            "+${cfg.package}/bin/capi remove ${name}"
          ];
        };
      }) config.services.capi.apps;
  };

}
