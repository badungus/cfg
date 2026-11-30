# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{ config, lib, pkgs, ... }:
{

nixpkgs.config.allowUnfree = true;

  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
    ];

hardware.bluetooth = {
  enable = true;
  powerOnBoot = true;
  settings = {
    General = {
      # Shows battery charge of connected devices on supported
      # Bluetooth adapters. Defaults to 'false'.
      Experimental = true;
      # When enabled other devices can connect faster to us, however
      # the tradeoff is increased power consumption. Defaults to
      # 'false'.
      FastConnectable = true;
    };
    Policy = {
      # Enable all controllers when they are found. This includes
      # adapters present on start as well as adapters that are plugged
      # in later on. Defaults to 'true'.
      AutoEnable = true;
    };
  };
};

  # Use grub boot loader
  boot.loader.grub = {
  enable = true;
  efiSupport = true;
  device = "nodev";
  useOSProber = true;
};
boot.loader.efi.canTouchEfiVariables = true;
boot.loader.efi.efiSysMountPoint = "/boot/efi";
boot.consoleLogLevel = 3;
time.hardwareClockInLocalTime = true;
zramSwap.enable = true;
  # networking.hostName = "nixos"; # Define your hostname.

  # Configure network connections interactively with nmcli or nmtui.
  networking.networkmanager.enable = true;
networking.hostName = "nixos";

nix.settings.experimental-features = ["flakes" "nix-command"];
  # Set your time zone.
  time.timeZone = "Europe/Zurich";

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Select internationalisation properties.
  # i18n.defaultLocale = "en_US.UTF-8";
  # console = {
  #   font = "Lat2-Terminus16";
  #   keyMap = "us";
  #   useXkbConfig = true; # use xkb.options in tty.
  # };

services.displayManager.dux-greeter = {
  enable = true;
  compositor = {
    name = "niri"; # Required. Can be also "hyprland" or "sway"
 };

  # Sync your user's Dux Modular Shell theme with the greeter. You'll probably want this
  configHome = "/home/badungus";

  # Save the logs to a file
  logs = {
    save = true; 
    path = "/tmp/dms-greeter.log";
  };
};

# Models are managed separately in ~/code/ki-kurs/ollama.nix
services.ollama.enable = true;



  # Enable the X11 windowing system.
  # services.xserver.enable = true;


  

  # Configure keymap in X11
  # services.xserver.xkb.layout = "us";
  # services.xserver.xkb.options = "eurosign:e,caps:escape";

  # Enable CUPS to print documents.
  # services.printing.enable = true;

  # Enable sound.
  # services.pulseaudio.enable = true;
  # OR
  # services.pipewire = {
  #   enable = true;
  #   pulse.enable = true;
  # };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.libinput.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.badungus = {
     isNormalUser = true;
     extraGroups = [ "wheel" "networkmanager" ]; # Enable ‘sudo’ for the user.
     packages = with pkgs; [
       tree
     ];
   };

programs.niri.enable = true;

  programs.chromium = {
    enable = true;
    extensions = ["dbepggeogbaibhgnhhndojpepiihcmeb"];
  };

programs.steam = {
  enable = true; # Master switch, already covered in installation
  remotePlay.openFirewall = true;  # Open ports in the firewall for Steam Remote Play
  dedicatedServer.openFirewall = true; # Open ports for Source Dedicated Server hosting
  # Other general flags if available can be set here.
};

environment.systemPackages = with pkgs;
[
python3
gcc
cmake
ninja
micromamba
ripgrep
fd
git
xournalpp
pdf4qt
_7zz
fastfetch
fetch
onedrive
(brave.override {
  commandLineArgs = "--disable-features=OutdatedBuildDetector,UseChromeOSDirectVideoDecoder,TouchpadOverscrollHistoryNavigation";
})
yazi
claude-code
p7zip
kitty
wl-clipboard
xwayland-satellite
pyright
typescript-language-server 
lua-language-server
clang-tools 
rust-analyzer 
gopls 
nixd
];

programs.nix-ld.enable = true;
programs.nix-ld.libraries = with pkgs; [
  stdenv.cc.cc.lib
  zlib
];

xdg.mime = {
  enable = true;
  defaultApplications = {
    "application/pdf" = "com.github.xournalpp.xournalpp.desktop";
  };
};
environment.sessionVariables.NIXOS_OZONE_WL = "1";

# Kitty's shell integration emulates bash startup but only probes for
# /etc/bash.bashrc (Debian/Arch layout), never NixOS's /etc/bashrc, so the
# prompt falls back to bash's builtin "bash-5.3$". Provide the path it wants.
environment.etc."bash.bashrc".text = "source /etc/bashrc";

programs.neovim = {
enable = true;
defaultEditor = true;
viAlias = true;
vimAlias = true;
# System-wide init, so it also applies to `sudo nvim` (root). Note: with
# this set, nvim no longer reads ~/.config/nvim/init.lua.
# Transparent background: kitty's own background (background_opacity 0.85)
# shows through, matching the other terminals. Re-applied after every
# :colorscheme change.
configure = {
packages.myPlugins.start = with pkgs.vimPlugins;
[nvim-lspconfig
    nvim-treesitter.withAllGrammars   # parsers, prebuilt by Nix
    (pkgs.vimUtils.buildVimPlugin {
      pname = "base46";
      version = "2026-11";
      src = pkgs.fetchFromGitHub {
        owner = "duxlabs-dev";
        repo = "base46";
        rev = "b3beb806e1a5de9ea883b9968274dd908a50ce94";
        hash = "sha256-B/S9RO+WvAz6A+3PbxThE+uvXpFS0ogMTt9KoXyNi/o=";
      };
      doCheck = false;  # skip the build's automatic "can every module be required" check
    })
];
customLuaRC = ''
  local groups = {
    "Normal", "NormalNC", "NormalFloat", "FloatBorder",
    "SignColumn", "LineNr", "CursorLineNr", "FoldColumn",
    "EndOfBuffer", "MsgArea", "WinSeparator",
  }
  local function transparent()
    for _, name in ipairs(groups) do
      local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
      hl.bg, hl.ctermbg = "NONE", "NONE"
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
  vim.api.nvim_create_autocmd("ColorScheme", { callback = transparent })
  transparent()
  vim.lsp.enable({
    "pyright", "ts_ls", "lua_ls", "clangd",
    "rust_analyzer", "gopls", "nixd",
  })
    vim.o.completeopt = "menu,menuone,noinsert,popup"
  vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client:supports_method("textDocument/completion") then
        vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
      end
    end,
  })
      -- Tree-sitter highlighting for every filetype that has a parser
    vim.api.nvim_create_autocmd("FileType", {
      callback = function(args) pcall(vim.treesitter.start, args.buf) end,
    })

    -- Tokyo Night that follows the wallpaper: every color's hue is rotated
    -- by the SAME amount (accent hue minus Tokyo Night blue, times the
    -- "harmony" strength from DMS settings), so contrast is preserved.
    -- Also turns Tokyo Night's orange into sky blue.
    local ok, base46 = pcall(require, "base46")
    if ok then
      local C = require("base46.colors")
      local get_builtin = base46.get_builtin_theme
      local recolor = { ["#ff9e64"] = "#7dcfff" }
      local function map_strings(t, f)
        for k, v in pairs(t) do
          if type(v) == "table" then map_strings(v, f)
          elseif type(v) == "string" then t[k] = f(v) end
        end
      end
      base46.get_builtin_theme = function(name)
        local t = get_builtin(name)
        if t and name == "tokyonight" then
          t = vim.deepcopy(t)
          map_strings(t, function(v) return recolor[v:lower()] or v end)
        end
        return t
      end
      local _, _, ref_hue = C.hex2jch("#7aa2f7")
      base46.theme_harmonize = function(tbl, accent, strength)
        local _, _, accent_hue = C.hex2jch(accent)
        if not accent_hue then return tbl end
        local shift = ((accent_hue - ref_hue + 180) % 360 - 180) * (strength or 1)
        map_strings(tbl, function(v)
          if not v:match("^#%x%x%x%x%x%x$") then return v end
          local j, c, h = C.hex2jch(v)
          if not j then return v end
          return C.jch2hex(j, c, (h + shift) % 360)
        end)
        return tbl
      end
    end

    -- Use dms when available (your user); otherwise (e.g. root) fall back
    -- to plain Tokyo Night from base46, which is installed system-wide
    if not pcall(vim.cmd.colorscheme, "dms") then
      pcall(function()
        require("base46").load("tokyonight")
        vim.g.colors_name = "tokyonight"
        vim.api.nvim_exec_autocmds("ColorScheme", {})  -- re-apply transparency
      end)
    end
'';
};
};

programs.dux-shell = {
enable = true;
systemd = {
enable = true;
restartIfChanged = true;
};
};
  # programs.firefox.enable = true;

  # List packages installed in system profile.
  # You can use https://search.nixos.org/ to find more packages (and options).
  # environment.systemPackages = with pkgs; [
  #   vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
  #   wget
  # ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:
services.upower.enable = true;
  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "26.05"; # Did you read the comment?

}

