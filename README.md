# cfg

All of this machine's config: the NixOS system config and the user dotfiles (through Home Manager).

```
flake.nix                    entry point (nixpkgs + home-manager)
hosts/nixos/                 system config (configuration.nix, hardware-configuration.nix)
home/home.nix                Home Manager: links dotfiles/ into ~/.config
dotfiles/                    niri, DankMaterialShell (dms), nvim, kitty, alacritty, cava, gtk
```

## Apply changes

```sh
sudo nixos-rebuild switch --flake ~/cfg#nixos
```

The dotfiles are symlinked (`~/.config/niri -> ~/cfg/dotfiles/niri`), so changes to them take effect right away, with no rebuild. Commit them as usual.

## New machine

1. Install NixOS and clone this repo to `~/cfg`.
2. Replace `hosts/nixos/hardware-configuration.nix` with the new machine's file from `/etc/nixos/`.
3. Run `sudo nixos-rebuild switch --flake ~/cfg#nixos`.
4. DMS plugins installed from git (for example DankDesktopWeather) are not tracked here. Reinstall them from DMS settings.
