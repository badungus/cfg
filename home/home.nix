{ config, lib, ... }:

let
  # Path to this repo on disk. Dotfiles are symlinked here (not copied into
  # the read-only Nix store), so apps like DMS/niri can still write to them
  # and every change shows up in `git status`.
  repo = "${config.home.homeDirectory}/cfg";
  link = name: config.lib.file.mkOutOfStoreSymlink "${repo}/dotfiles/${name}";

  dotfiles = [
    "niri"
    "dms"
    "nvim"
    "kitty"
    "alacritty"
    "cava"
    "gtk-3.0"
    "gtk-4.0"
    "mimeapps.list"
  ];
in
{
  home.username = "badungus";
  home.homeDirectory = "/home/badungus";
  home.stateVersion = "26.05";

  xdg.configFile =
    lib.genAttrs dotfiles (name: { source = link name; })
    // {
      # DMS reads ~/.config/DankMaterialShell, which points at dms.
      "DankMaterialShell".source = link "dms";
    };

  programs.home-manager.enable = true;
}
