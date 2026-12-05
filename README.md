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

## Installation

How to set up a new machine from this repo.

### 1. Install NixOS

Install NixOS with the graphical or minimal ISO. Things to set during install:

- **Username `badungus`.** The config and Home Manager are written for this user (`users.users.badungus` in `configuration.nix`, `home.username` in `home/home.nix`). To use a different name, change both, plus `home.homeDirectory`.
- **EFI partition at `/boot/efi`.** The config uses GRUB on EFI with that mount point. If the installer put the EFI partition at `/boot`, change `boot.loader.efi.efiSysMountPoint` in `configuration.nix` before rebuilding, or the machine won't boot.

### 2. Clone the repo

The stock install has no git and no flakes yet, so get git temporarily:

```sh
nix-shell -p git --run "git clone https://github.com/badungus/cfg.git ~/cfg"
```

It has to be at `~/cfg`: `home/home.nix` symlinks the dotfiles from that path.

### 3. Use this machine's hardware config

```sh
cp /etc/nixos/hardware-configuration.nix ~/cfg/hosts/nixos/
```

Without this step the system gets the other machine's disks and kernel modules and won't boot. Don't commit this file from the new machine unless it is going to be the only one.

### 4. Build

```sh
sudo nixos-rebuild switch --flake ~/cfg#nixos \
  --option experimental-features "nix-command flakes"
```

The `--option` is only needed this first time: after it, the config turns flakes on itself. The first build compiles the patched niri (see above), which takes a while.

If `~/.config` already has some of these folders (for example from a first login), Home Manager renames them to `*.hm-bak` and links the repo in their place.

### 5. Reboot and log in

Reboot, then log in through the greeter (niri + DMS). Check that the links point at the repo:

```sh
readlink -f ~/.config/niri ~/.config/DankMaterialShell ~/.local/state/dms
# ~/cfg/dotfiles/niri, ~/cfg/dotfiles/dms, ~/cfg/dotfiles/dms-state
```

### 6. After the first login

- **DMS plugins:** plugins installed from git (for example DankDesktopWeather) aren't tracked here; reinstall them from DMS settings. Only `desktopBarWidget` is part of the repo.
- **Desktop widget layout:** DMS saves widget positions per monitor, keyed by connector name (`eDP-1`, `DP-2`, …), in `dotfiles/dms-state/session.json`. A monitor with no saved layout shows every widget centered at the default size. Arrange them once (or copy another monitor's entries) and commit `session.json`. Find the connector names with `niri msg outputs`.
- **Monitors:** niri's output defaults are used. For other scaling or arrangement, add `dotfiles/niri/cfg/outputs.kdl` (see the comment in `dotfiles/niri/config.kdl`).

### Keeping machines in sync

DMS writes into the repo while it runs (`session.json`, `settings.json`, theme colors), so commit or stash those before `git pull`, or the pull can conflict or be overwritten by the running shell. After pulling, `systemctl --user restart dms` loads the new state. Rebuild only when `.nix` files changed.
