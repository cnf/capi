{ config, lib, pkgs, ... }:

let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.services.capi;
in
{
  options.services.capi = {
    enable = mkEnableOption "Caddy-based localhost application routing";

    port = mkOption {
      type = types.port;
      default = 80;
      description = "Loopback HTTP port used by Caddy.";
    };

    users = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "alice" ];
      description = ''
        Local users allowed to access Caddy's administrative Unix socket
        and therefore register and unregister routes with capi.
      '';
    };
  };

  config = mkIf cfg.enable {
    users.groups.capi = { };

    users.users = lib.genAttrs cfg.users (_: {
      extraGroups = [ "capi" ];
    });

    systemd.tmpfiles.rules = [
      "d /run/capi 2770 caddy capi -"
    ];

    services.caddy = {
      enable = true;
      group = "capi";
      enableReload = false;
      openFirewall = false;

      settings = {
        admin = {
          listen = "unix//run/capi/admin.sock|0660";
          config.persist = false;
        };

        apps.http = {
          http_port = cfg.port;
          servers.srv0 = {
            listen = [
              "127.0.0.1:${toString cfg.port}"
              "[::1]:${toString cfg.port}"
            ];

            automatic_https.disable = true;

            routes = [
              {
                "@id" = "capi-fallback";
                handle = [
                  {
                    handler = "static_response";
                    status_code = 404;
                    body = "No application registered for this hostname.";
                  }
                ];
              }
            ];
          };
        };
      };
    };

    systemd.services.caddy.serviceConfig = {
      UMask = "0002";
      AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
    };
  };
}
