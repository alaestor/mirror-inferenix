# Lightweight pure-Nix TOML generator for NixOS module `settings`.
# Avoids pulling in `remarshal` / Rust bootstrap chains for `pkgs.formats.toml`.
{ lib, pkgs }:
let
  tomlValueType = lib.types.oneOf [
    lib.types.bool
    lib.types.int
    lib.types.float
    lib.types.str
    lib.types.path
    (lib.types.listOf tomlValueType)
    (lib.types.attrsOf tomlValueType)
  ];

  escapeKey =
    k: if builtins.match "^[A-Za-z0-9_-]+$" k != null then k else builtins.toJSON k;

  renderScalar =
    v:
    if builtins.isBool v then
      (if v then "true" else "false")
    else if builtins.isInt v || builtins.isFloat v then
      toString v
    else if builtins.isPath v then
      builtins.toJSON (toString v)
    else if builtins.isString v then
      builtins.toJSON v
    else if builtins.isList v then
      "[ " + lib.concatMapStringsSep ", " renderScalar v + " ]"
    else
      throw "inferenix toml: unsupported value type";

  renderTable =
    prefix: attrs:
    let
      isTable = _k: v: builtins.isAttrs v && !lib.isDerivation v;
      scalars = lib.filterAttrs (k: v: !(isTable k v)) attrs;
      tables = lib.filterAttrs isTable attrs;
      header = lib.optionalString (prefix != [ ]) (
        "[${lib.concatMapStringsSep "." escapeKey prefix}]\n"
      );
      scalarLines = lib.concatStrings (
        lib.mapAttrsToList (k: v: "${escapeKey k} = ${renderScalar v}\n") scalars
      );
      tableBlocks = lib.concatStrings (
        lib.mapAttrsToList (k: v: "\n" + renderTable (prefix ++ [ k ]) v) tables
      );
    in
    header + scalarLines + tableBlocks;
in
{
  type = lib.types.attrsOf tomlValueType;
  generate = name: attrs: pkgs.writeText name (renderTable [ ] attrs);
}
