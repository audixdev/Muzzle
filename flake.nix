{
  description = "Muzzle: a privacy-focused, lightweight user.js for Firefox";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Only used by `nix flake check`, to build a test Home Manager config.
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, home-manager }:
    let
      version = "1.0.0";
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      src = nixpkgs.lib.fileset.toSource {
        root = ./.;
        fileset = nixpkgs.lib.fileset.unions [
          ./user.js
          ./user-overrides.example.js
          ./scripts
          ./tools
          ./tests
          ./LICENSE
        ];
      };

      hmModule = pkgs: import ./nix/hm-module.nix { muzzle = self.packages.${pkgs.stdenv.hostPlatform.system}.default; };
    in
    {
      packages = forAll (pkgs: {
        default = pkgs.stdenvNoCC.mkDerivation {
          pname = "muzzle";
          inherit version src;
          dontBuild = true;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/muzzle $out/bin
            cp -r user.js user-overrides.example.js scripts LICENSE $out/share/muzzle/
            for s in install uninstall; do
              cat > $out/bin/muzzle-$s <<EOF
            #!${pkgs.runtimeShell}
            export PATH=${pkgs.lib.makeBinPath (with pkgs; [ coreutils gawk gnugrep gnused findutils ])}:\$PATH
            exec ${pkgs.bash}/bin/bash $out/share/muzzle/scripts/$s.sh "\$@"
            EOF
              chmod +x $out/bin/muzzle-$s
            done
            runHook postInstall
          '';
          meta = {
            description = "A privacy-focused, lightweight user.js for Firefox";
            homepage = "https://github.com/audixdev/Muzzle";
            license = pkgs.lib.licenses.mpl20;
            platforms = pkgs.lib.platforms.linux;
          };
        };
      });

      homeManagerModules.default = { pkgs, ... }@args: hmModule pkgs args;
      # Newer Home Manager docs call these homeModules.
      homeModules.default = self.homeManagerModules.default;

      checks = forAll (pkgs: {
        lint = pkgs.runCommand "muzzle-lint" { nativeBuildInputs = [ pkgs.python3 ]; } ''
          cd ${src}
          python3 tools/lint-prefs.py
          touch $out
        '';

        shellcheck = pkgs.runCommand "muzzle-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
          cd ${src}
          shellcheck -x scripts/*.sh tests/*.sh tools/*.sh
          touch $out
        '';

        scripts = pkgs.runCommand "muzzle-scripts"
          { nativeBuildInputs = with pkgs; [ bash coreutils gawk gnugrep gnused findutils diffutils ]; }
          ''
            cp -r ${src} src && chmod -R u+w src
            patchShebangs src
            bash src/tests/test-scripts.sh
            touch $out
          '';

        # Build a small Home Manager config with the module and check that
        # Muzzle ends up in the profile's user.js, before the user's settings.
        home-manager-module =
          let
            hm = home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              modules = [
                self.homeManagerModules.default
                {
                  home = { username = "test"; homeDirectory = "/home/test"; stateVersion = "25.11"; };
                  programs.firefox = {
                    enable = true;
                    profiles.default.settings."browser.search.suggest.enabled" = true;
                  };
                  programs.muzzle = {
                    enable = true;
                    overrides = ''user_pref("dom.security.https_only_mode", false);'';
                  };
                }
              ];
            };
            files = hm.config.home.file;
            userJs = nixpkgs.lib.findFirst (f: nixpkgs.lib.hasSuffix "/user.js" f.target) null (
              builtins.attrValues files
            );
          in
          pkgs.runCommand "muzzle-hm-module" { text = userJs.text; passAsFile = [ "text" ]; } ''
            f=$textPath
            grep -qF "// Muzzle: a privacy-focused" $f
            grep -qF 'OVERRIDES: programs.muzzle.overrides' $f
            # Muzzle's value comes first, the user's setting after it.
            a=$(grep -n 'browser.search.suggest.enabled", false' $f | cut -d: -f1)
            b=$(grep -n 'browser.search.suggest.enabled", true' $f | cut -d: -f1)
            [ "$a" -lt "$b" ]
            touch $out
          '';
      });

      formatter = forAll (pkgs: pkgs.nixfmt-rfc-style);
    };
}
