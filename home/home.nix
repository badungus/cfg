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
  # nixpkgs-unstable + home-manager master are both rolling; the version
  # numbers drift apart between `nix flake update`s, which is harmless.
  home.enableNixpkgsReleaseCheck = false;

  xdg.configFile =
    lib.genAttrs dotfiles (name: { source = link name; })
    // {
      # DMS reads ~/.config/DankMaterialShell, which points at dms.
      "DankMaterialShell".source = link "dms";
    };

  # DMS session state (desktop widget positions, wallpaper, …). The whole folder
  # is linked, not just session.json: DMS saves with atomic writes (temp file +
  # rename), which would replace a symlinked file with a regular one. Only
  # session.json is tracked; the rest (pam, wellbeing, notepad, app usage) is
  # git-ignored.
  home.file.".local/state/dms".source = link "dms-state";

  # Wallpapers live in the repo (session.json references them by path).
  # Static images are tracked; animated/ is git-ignored because of file size.
  home.file."Pictures/Wallpapers".source = link "wallpapers";

  programs.bash = {
    enable = true;
    # micromamba shell hook (Nix workaround): the Nix package's hook points at
    # ".mamba-wrapped", which refuses to activate; rewrite that path to the
    # "micromamba" wrapper so `micromamba activate` works (also in VS Code).
    initExtra = ''
      if command -v micromamba >/dev/null 2>&1; then
          eval "$(micromamba shell hook --shell bash | sed "s|/nix/store/[^\"]*/bin/.mamba-wrapped|$(command -v micromamba)|g")"
      fi
    '';
  };

  programs.home-manager.enable = true;
}
