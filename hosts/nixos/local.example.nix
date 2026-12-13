# Per-device settings. Copy to /etc/nixos/local.nix on a machine that needs
# them; it is imported by configuration.nix if present and is not in git.
# This example is the desktop with the NVIDIA GPU.
{ config, ... }:
{
  # Also turns on nixpkgs cudaSupport and ollama-cuda in configuration.nix.
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    modesetting.enable = true;
    open = true;
    package = config.boot.kernelPackages.nvidiaPackages.latest;  # 615.x — 595 hangs DX12 games (Xid 109)
  };
}
