# cfg

All of this machine's config: the NixOS system config and the user dotfiles (through Home Manager).

```
flake.nix                    entry point (nixpkgs + home-manager)
hosts/nixos/                 system config (configuration.nix, hardware-configuration.nix)
                             + niri patch (niri-swipe-binds.nix, *.patch)
home/home.nix                Home Manager: links dotfiles/ into ~/.config
dotfiles/                    niri, DankMaterialShell (dms), nvim, kitty, cava, gtk
userscripts/                 browser userscripts (Tampermonkey)
```

## Apply changes

```sh
sudo nixos-rebuild switch --flake ~/cfg#nixos
```

Run it in a normal terminal: sudo needs one to ask for the password.

The dotfiles are symlinked (`~/.config/niri -> ~/cfg/dotfiles/niri`), so changes to them take effect right away, with no rebuild. Commit them as usual.

New files must be `git add`ed before rebuilding: the flake only sees files git knows about.

## niri window widths

`dotfiles/niri/scripts/fit-width.py` keeps the windows on screen filling exactly one screen width (50/50, 33/67, 33/33/33), so no window is ever cut in half. The keybinds in `dotfiles/niri/cfg/binds.kdl` call it: resizing (Super+R, Super+Minus/Equal, Super+F), moving focus (Super+H/L, Super+Home/End, touchpad), moving windows (Super+Shift+H/L, to other workspaces) and closing (Super+Q). The rules are documented at the top of the script.

## Patched niri

niri is built with `hosts/nixos/niri-touchpad-swipe-binds.patch`, which adds
`TouchpadSwipeLeft` / `TouchpadSwipeRight` bind triggers (three-finger sideways
swipe; one swipe runs the bind once). `binds.kdl` uses them to make the swipe
behave like Super+H/L. Applied by `hosts/nixos/niri-swipe-binds.nix`; see that
file for details.

- niri is no longer downloaded prebuilt: every niri update compiles from source.
- If an update changes the patched code, the rebuild fails at the patch step. Update the patch, or go back to stock niri.
- Back to stock niri: remove the `./niri-swipe-binds.nix` import from `hosts/nixos/configuration.nix` and the two `TouchpadSwipe` binds from `binds.kdl` (stock niri rejects them), then rebuild and log in again.

## New machine

1. Install NixOS and clone this repo to `~/cfg`.
2. Replace `hosts/nixos/hardware-configuration.nix` with the new machine's file from `/etc/nixos/`.
3. Run `sudo nixos-rebuild switch --flake ~/cfg#nixos` (the first build compiles the patched niri, which takes a while).
4. DMS plugins installed from git (for example DankDesktopWeather) are not tracked here. Reinstall them from DMS settings.
