{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.hardware.macbook12-audio;
in

{
  options.hardware.macbook12-audio = {
    enable = mkEnableOption "MacBook 12\" audio driver support";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ./default.nix { kernel = config.boot.kernelPackages.kernel; };
      defaultText = "pkgs.callPackage ./default.nix { kernel = config.boot.kernelPackages.kernel; }";
      description = "The MacBook 12\" audio driver package to use.";
    };
  };

  config = mkIf cfg.enable {
    boot.extraModulePackages = [ cfg.package ];
    boot.kernelModules = [ "snd-hda-codec-cs420x" "snd-hda-codec-cirrus" ];
  };
}

