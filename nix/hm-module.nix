# Home Manager module: put Muzzle into Firefox profiles managed by
# programs.firefox.
{ muzzle }:
{ config, lib, ... }:
let
  cfg = config.programs.muzzle;
in
{
  options.programs.muzzle = {
    enable = lib.mkEnableOption "Muzzle, a privacy-focused, lightweight user.js for Firefox";

    profiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "default" ];
      example = [ "default" "work" ];
      description = ''
        Names of programs.firefox.profiles to apply Muzzle to. The profiles
        must be defined there too.
      '';
    };

    overrides = lib.mkOption {
      type = lib.types.lines;
      default = "";
      example = ''
        user_pref("browser.search.suggest.enabled", true);
      '';
      description = ''
        user_pref lines applied after Muzzle (see user-overrides.example.js).
        Values in programs.firefox.profiles.<name>.settings and extraConfig
        also win over Muzzle, since Muzzle goes into preConfig.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = map (name: {
      assertion = config.programs.firefox.profiles ? ${name};
      message = "programs.muzzle.profiles: no programs.firefox.profiles.${name} is defined.";
    }) cfg.profiles;

    programs.firefox.profiles = lib.genAttrs cfg.profiles (_: {
      # preConfig comes before settings and extraConfig in the generated
      # user.js, so anything set there overrides Muzzle.
      preConfig = lib.mkBefore (
        builtins.readFile "${muzzle}/share/muzzle/user.js"
        + lib.optionalString (cfg.overrides != "") ''

          /*** OVERRIDES: programs.muzzle.overrides ***/
          ${cfg.overrides}
        ''
      );
    });
  };
}
