{
  description = "A typed, lazy expression and declaration language";

  nixConfig = {
    extra-substituters = ["https://cache.froment.software"];
    extra-trusted-public-keys = ["homelab-cache-1:ZaUHSv8slKsAKc9kd0AGI8p1HUjUumfho7ShgUVlnUg="];
  };

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    git-hooks,
    ...
  }: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    inherit (pkgs) lib;

    # Upstream Odin release binary pinned to dev-2026-11a.
    odin = pkgs.stdenv.mkDerivation {
      pname = "odin";
      version = "dev-2026-11a";
      src = pkgs.fetchurl {
        url = "https://github.com/odin-lang/Odin/releases/download/dev-2026-11a/odin-linux-amd64-dev-2026-11a.tar.gz";
        sha256 = "65c9f6e97d6f8a30930e151f270ce5aeaa98fe8b2ba49fe067394e2af04f7618";
      };
      nativeBuildInputs = [pkgs.makeWrapper];
      dontBuild = true;
      dontStrip = true;
      dontPatchELF = true;
      installPhase = ''
        mkdir -p $out/lib/odin $out/bin
        cp -r . $out/lib/odin
        makeWrapper $out/lib/odin/odin $out/bin/odin \
          --set-default ODIN_ROOT $out/lib/odin/ \
          --prefix PATH : ${lib.makeBinPath [pkgs.clang pkgs.lld]}
      '';
    };

    preCommitCheck = git-hooks.lib.${system}.run {
      package = pkgs.prek;
      src = ./.;
      hooks = {
        alejandra.enable = true;
        deadnix.enable = true;
        statix.enable = true;
        end-of-file-fixer.enable = true;
        trim-trailing-whitespace.enable = true;
      };
    };

    lexPkg = pkgs.stdenv.mkDerivation {
      pname = "lex";
      version = "0.1.0";
      src = ./.;
      nativeBuildInputs = [odin];
      buildPhase = ''
        export HOME=$TMPDIR
        odin build src/cli -collection:lex=src -out:lex -o:speed
      '';
      installPhase = ''
        mkdir -p $out/bin
        cp lex $out/bin/lex
      '';
    };
  in {
    packages.${system} = {
      default = lexPkg;
      lex = lexPkg;
      inherit odin;
    };

    checks.${system} = {
      pre-commit = preCommitCheck;
      lex = pkgs.runCommand "lex-check" {nativeBuildInputs = [odin];} ''
        export HOME=$TMPDIR
        cp -r ${./.} $TMPDIR/source
        chmod -R u+w $TMPDIR/source
        cd $TMPDIR/source
        odin run tools/lextool -collection:lex=src -- ci
        touch $out
      '';
    };

    formatter.${system} = pkgs.alejandra;

    devShells.${system}.default = pkgs.mkShell {
      packages = [odin] ++ preCommitCheck.enabledPackages;
      inherit (preCommitCheck) shellHook;
    };
  };
}
