{ writeShellApplication
, curl
, jq
, util-linux
}:

writeShellApplication {
  name = "capi";
  runtimeInputs = [ curl jq util-linux ];
  text = builtins.readFile ./capi.sh;
}
