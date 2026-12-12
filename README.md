# capi

`capi` gives local web applications memorable hostnames without requiring
per-app ports in the browser or a manually maintained proxy configuration.

Caddy listens only on `127.0.0.1` and `::1`. Applications are registered at
runtime through Caddy's Admin API over a permission-controlled Unix socket.

## Flake outputs

- `packages.<system>.default` / `packages.<system>.capi`
- `nixosModules.default`
- `homeManagerModules.default`

## NixOS

Add the flake as an input and import its NixOS module:

```nix
{
  inputs.capi.url = "github:YOUR-USER/capi";

  outputs = { nixpkgs, capi, ... }: {
    nixosConfigurations.my-host = nixpkgs.lib.nixosSystem {
      modules = [
        capi.nixosModules.default
        ({ ... }: {
          services.capi = {
            enable = true;
            users = [ "my-user" ];
            # port = 80; # default
          };
        })
      ];
    };
  };
}
```

The module configures the system Caddy service, creates the `capi` group,
and adds the listed users to it so they can access `/run/capi/admin.sock`.
Caddy's Admin API is not exposed over TCP.

Caddy binds only to `127.0.0.1:<port>` and `[::1]:<port>`. The firewall is
not opened. Automatic HTTPS and Caddy config persistence are disabled.

## Home Manager

Import `capi.homeManagerModules.default` and enable the program:

```nix
{
  imports = [ capi.homeManagerModules.default ];

  programs.capi.enable = true;
}
```

Alternatively, install `capi.packages.${system}.default` directly.

## Usage

```sh
capi add mise 8123
capi add grafana 3000
capi add app-with-socket unix//run/user/1000/app.sock

capi list
capi remove mise
```

This creates routes such as `http://mise.localhost` and
`http://grafana.localhost`.

Names are lowercase DNS labels (letters, digits and hyphens). Numeric
upstreams are interpreted as `localhost:<port>`. Unix socket upstreams use
Caddy's `unix//absolute/path` syntax.

For Unix socket upstreams, the Caddy service user must have permission to
connect to the application's socket.

## Lifecycle integration

A user service can register and unregister itself with:

```nix
systemd.user.services.myapp = {
  # ...
  serviceConfig = {
    ExecStartPost = "${config.programs.capi.package}/bin/capi add myapp 8123";
    ExecStopPost = "${config.programs.capi.package}/bin/capi remove myapp";
  };
};
```

Use the package path supplied by the flake or Home Manager's configured
`programs.capi.package`. `ExecStopPost` is intentionally idempotent and runs
even when service startup fails.

`capi add` updates an existing registration. `capi remove` succeeds if the
registration is already absent. Calls are serialized with a lock in
`/run/capi`.

## Notes

- The NixOS module's `services.capi.users` option controls access to the
  administrative socket. Add each account that should be able to run `capi`.
- The Admin API is powerful: anyone with access to the socket can change
  Caddy's complete runtime configuration.
- `capi` does not manage application processes, readiness, or upstream socket
  permissions. It only registers routing.
- Since Caddy's config persistence is disabled, a Caddy restart clears dynamic
  routes. Applications started afterwards register normally; already-running
  applications would need to re-register (or be restarted) after a Caddy restart.
- The initial implementation targets Linux/NixOS and uses the NixOS Caddy
  module.
