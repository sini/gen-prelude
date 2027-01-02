# Process-plane cells for gen-prelude, run outside the build sandbox under the column's own
# evaluator (`ci --tests-process`).
#
# `absorb` on a string twin whose context references an unbuilt flake source: `builtins.appendContext`
# aborts uncatchably on Nix and Determinate when the referenced store path is not yet in the store,
# whereas Nix string concatenation (`kept + lost`) unions contexts without requiring store-path
# validity. Each evaluation writes fresh random bytes into a tracked file of a temporary git flake
# so the source path is genuinely absent from the store on every run.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      apps.tests-process.program = pkgs.writeShellScriptBin "tests-process" ''
        set -euo pipefail
        export PATH=${
          pkgs.lib.makeBinPath [
            pkgs.coreutils
            pkgs.git
            pkgs.gnugrep
            pkgs.gnused
          ]
        }:$PATH
        libSrc=${../lib}

        TMPDIR=$(mktemp -d)
        trap 'rm -rf "$TMPDIR"' EXIT
        export HOME="$TMPDIR/home"
        export XDG_CACHE_HOME="$TMPDIR/cache"
        mkdir -p "$HOME" "$XDG_CACHE_HOME"

        echo "evaluator: $(nix-instantiate --version | sed -n 1p)"

        F="$TMPDIR/unbuilt-flake"
        mkdir -p "$F"
        {
          printf '{\n  outputs = { self }:\n    let\n      prelude = import %s;\n' "$libSrc"
          cat <<'NIX'
              site = { fn = "gen-x.door"; subject = "the collapse"; at = ""; };
              tok = builtins.substring 0 0 "''${self}" + "a";
              drvPlain = {
                type = "derivation";
                outPath = builtins.unsafeDiscardStringContext "''${self}";
              };
              drvCtx = {
                type = "derivation";
                outPath = "''${self}";
              };
            in
            {
              str-kept-val = prelude.absorb site "a" [ tok ];
              str-kept-ctx = builtins.length (
                builtins.attrNames (builtins.getContext (prelude.absorb site "a" [ tok ]))
              );
              str-kept-try = (builtins.tryEval (prelude.absorb site "a" [ tok ])).success;
              str-ctx-first = builtins.length (
                builtins.attrNames (builtins.getContext (prelude.absorb site tok [ "a" ]))
              );
              drv-same = (prelude.absorb site drvCtx [ drvCtx ]).outPath == drvCtx.outPath;
              drv-miss = (builtins.tryEval (prelude.absorb site drvPlain [ drvCtx ])).success;
              list-same = (prelude.absorb site [ tok ] [ [ tok ] ]) == [ "a" ];
              list-miss = (builtins.tryEval (prelude.absorb site [ "a" ] [ [ tok ] ])).success;
            };
        }
        NIX
        } > "$F/flake.nix"

        git -C "$F" -c init.defaultBranch=main init -q .
        printf 'init\n' > "$F/nonce"
        git -C "$F" add -A

        ran=0
        die() {
          echo "tests-process: FAILED at cell $1: $2" >&2
          exit 1
        }

        evalCell() {
          local arm="$1"
          local want="$2"
          local salt
          salt=$(od -An -tx1 -N 16 /dev/urandom | tr -d ' \n')
          printf '%s-%s-%s\n' "$arm" "$ran" "$salt" > "$F/nonce"

          local rc=0
          local out
          out=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --json "$F#$arm" 2>"$TMPDIR/err") || rc=$?
          ran=$((ran + 1))

          if [ "$rc" -ne 0 ]; then
            die "$arm" "expected exit 0, got rc=$rc: $(tail -n 5 "$TMPDIR/err")"
          fi
          local val
          val=$(printf '%s\n' "$out" | tail -n 1)
          if [ "$val" != "$want" ]; then
            die "$arm" "expected $want, got '$val'"
          fi
        }

        evalCell str-kept-val '"a"'
        evalCell str-kept-ctx '1'
        evalCell str-kept-try 'true'
        evalCell str-ctx-first '1'
        evalCell drv-same 'true'
        evalCell drv-miss 'false'
        evalCell list-same 'true'
        evalCell list-miss 'false'

        [ "$ran" = "8" ] || die runner "expected 8 evaluations, ran $ran"
        echo "tests-process: 8 cells, unbuilt-source absorb passed"
      '';
    };
}
