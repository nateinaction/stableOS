{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.stableos.desktop;

  # Default to horizontal workspaces so COSMIC's built-in 4-finger swipe
  # switches workspaces left/right; users can still override this in COSMIC
  # Settings (~/.config/cosmic/com.system76.CosmicComp/v1/workspaces).
  cosmicWorkspaceDefaults = pkgs.writeTextDir "share/cosmic/com.system76.CosmicComp/v1/workspaces" ''
    (
        workspace_mode: OutputBound,
        workspace_layout: Horizontal,
        action_on_typing: None,
        workspace_wraparound: true,
    )
  '';

  # Upstream COSMIC 1.12.0 ships com.system76.CosmicWorkspaces.desktop and
  # com.system76.CosmicAppLibrary.desktop without Name[es] entries (causing the
  # top-bar Workspaces/Applications buttons to fall back to English under es*
  # locales), and com.system76.CosmicPanelAppButton.desktop with a `Name[es]==`
  # typo. Shadow only those .desktop files via hiPrio so no COSMIC Rust packages
  # need to be rebuilt; guards keep upgrades safe once upstream adds them.
  cosmicDesktopEntryI18nFix = pkgs.runCommand "cosmic-desktop-entry-es-fix" { } ''
    mkdir -p "$out/share/applications"

    patch_name_es() {
      local src="$1"
      local dst="$out/share/applications/$(basename "$src")"
      local label="$2"
      if grep -q '^Name\[es\]=' "$src"; then
        cp "$src" "$dst"
      else
        awk -v label="$label" '
          !inserted && /^Name=/ { print; print "Name[es]=" label; inserted = 1; next }
          { print }
        ' "$src" > "$dst"
      fi
    }

    patch_name_es \
      "${pkgs.cosmic-workspaces-epoch}/share/applications/com.system76.CosmicWorkspaces.desktop" \
      "Espacios de trabajo"

    patch_name_es \
      "${pkgs.cosmic-app-library}/share/applications/com.system76.CosmicAppLibrary.desktop" \
      "Aplicaciones"

    sed 's/^Name\[es\]==/Name[es]=/' \
      "${pkgs.cosmic-applets}/share/applications/com.system76.CosmicPanelAppButton.desktop" \
      > "$out/share/applications/com.system76.CosmicPanelAppButton.desktop"
  '';
in
{
  options.stableos.desktop = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the COSMIC desktop environment and workstation audio/peripheral stack.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0006 (COSMIC desktop), ADR 0017 (Alacritty), ADR 0020 (NixOS base)
    services = {
      desktopManager.cosmic.enable = true;
      displayManager.cosmic-greeter.enable = true;

      pulseaudio.enable = false;
      pipewire = {
        enable = true;
        alsa = {
          enable = true;
          support32Bit = true;
        };
        pulse.enable = true;
      };

      udisks2.enable = true;
      printing.enable = true;
      fwupd.enable = true;
    };

    security.rtkit.enable = true;

    hardware = {
      bluetooth.enable = true;
      graphics.enable = true;
    };

    # Personal Nerd Fonts are managed by Home Manager (ADR 0023); keep the OS
    # layer limited to default system font coverage.
    fonts.enableDefaultPackages = true;

    environment.systemPackages = [
      (lib.hiPrio cosmicWorkspaceDefaults)
      (lib.hiPrio cosmicDesktopEntryI18nFix)
      pkgs.alacritty
      # Wayland CLI clipboard parity (wl-copy/wl-paste) for Helix and CLI tools
      # like gh; kept in the desktop layer rather than headless base/dotfiles.
      # Prefer the Rust implementation over C wl-clipboard (Principle 3).
      pkgs.wl-clipboard-rs
    ];

    # Persist desktop and laptop service state across ephemeral root boots.
    # /etc/cups is a NixOS-managed symlink; runtime printer state lives in /var/lib/cups.
    stableos.impermanence.extraDirectories = [
      "/var/lib/AccountsService"
      "/var/lib/bluetooth"
      "/var/lib/colord"
      "/var/lib/cups"
      "/var/lib/fwupd"
      "/var/lib/power-profiles-daemon"
      "/var/lib/systemd/backlight"
      "/var/lib/systemd/rfkill"
      "/var/lib/upower"
    ];
  };
}
