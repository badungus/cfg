# niri with bindable three-finger touchpad swipes.
#
# Adds two bind triggers to niri: TouchpadSwipeLeft / TouchpadSwipeRight
# (three fingers sideways), used in dotfiles/niri/cfg/binds.kdl. One swipe
# runs the bind once instead of scrolling the view. Without such a bind, or
# in the overview, the swipe behaves exactly like stock niri. The direction
# follows the touchpad's natural-scroll setting, like niri's TouchpadScroll
# binds.
#
# Cost: niri is no longer downloaded prebuilt; every niri update compiles
# from source (several minutes). If an update changes the patched code, the
# build fails at the patch step: update the patch, or remove this module.
#
# To go back to stock niri, delete the `./niri-swipe-binds.nix` import in
# configuration.nix (and the TouchpadSwipe binds, which stock niri rejects).
{ ... }:
{
  nixpkgs.overlays = [
    (final: prev: {
      niri = prev.niri.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./niri-touchpad-swipe-binds.patch ];
      });
    })
  ];
}
