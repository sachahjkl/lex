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
    formula = {
      url = "github:sachahjkl/formula/72d067743d455e4d264944f8d5ff28dfe98a6283";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.git-hooks.follows = "git-hooks";
    };
  };

  outputs = {
    nixpkgs,
    git-hooks,
    formula,
    ...
  }: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    formulaPkg = formula.packages.${system}.default;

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

    lexPkg = pkgs.stdenvNoCC.mkDerivation {
      pname = "lex";
      version = "0.1.0";
      src = ./.;
      nativeBuildInputs = [formulaPkg];
      buildPhase = ''
        export HOME=$TMPDIR
        formula build build.fm --release --collection lex=src --out build
      '';
      installPhase = ''
        mkdir -p $out/bin
        cp build/lex $out/bin/lex
        chmod 0755 $out/bin/lex
      '';
      meta = {
        description = "A typed, lazy expression and declaration language";
        homepage = "https://lex.modus.systems/";
        license = pkgs.lib.licenses.mit;
        mainProgram = "lex";
        platforms = ["x86_64-linux"];
      };
    };
  in {
    packages.${system} = {
      default = lexPkg;
      lex = lexPkg;
      formula = formulaPkg;
    };

    checks.${system} = {
      pre-commit = preCommitCheck;
      lex = pkgs.runCommand "lex-check" {nativeBuildInputs = [formulaPkg];} ''
        export HOME=$TMPDIR
        cp -r ${./.} $TMPDIR/source
        chmod -R u+w $TMPDIR/source
        cd $TMPDIR/source
        formula build tools/lextool/build.fm --collection lex=src --out build
        ./build/lextool ci
        touch $out
      '';
    };

    formatter.${system} = pkgs.alejandra;

    devShells.${system}.default = pkgs.mkShell {
      packages = [formulaPkg] ++ preCommitCheck.enabledPackages;
      inherit (preCommitCheck) shellHook;
    };
  };
}
