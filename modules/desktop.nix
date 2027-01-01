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

  # Upstream COSMIC maps the Terminal system action (Super+T) to cosmic-term.
  # Patch only the Terminal entry via hiPrio so Alacritty (ADR 0017) is the
  # system default terminal while inheriting all other upstream actions safely.
  cosmicSystemActions = pkgs.runCommand "cosmic-system-actions-alacritty" { } ''
    src="${pkgs.cosmic-settings-daemon}/share/cosmic/com.system76.CosmicSettings.Shortcuts/v1/system_actions"
    dst="$out/share/cosmic/com.system76.CosmicSettings.Shortcuts/v1/system_actions"
    mkdir -p "$(dirname "$dst")"
    sed 's/Terminal: "cosmic-term"/Terminal: "alacritty"/' "$src" > "$dst"
    grep -q 'Terminal: "alacritty"' "$dst"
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
    # Ref: ADR 0025 (minimal COSMIC on NixOS, supersedes ADR 0006), ADR 0014 (Helix),
    # ADR 0017 (Alacritty), ADR 0020 (NixOS base), ADR 0022 (Nix-native delivery)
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

    # Keep COSMIC minimal: omit duplicate and optional standalone apps in favor
    # of core OS choices (Alacritty, Helix, declarative Nix/Flatpak; ADRs 0014,
    # 0017, 0022, 0025) and Home Manager. Core COSMIC components (files,
    # screenshot, settings, theme bundles) stay installed.
    environment = {
      cosmic.excludePackages = with pkgs; [
        cosmic-edit
        cosmic-player
        cosmic-reader
        cosmic-store
        cosmic-term
        cosmic-viewer
        cosmic-wallpapers
      ];

      systemPackages = [
        (lib.hiPrio cosmicWorkspaceDefaults)
        (lib.hiPrio cosmicSystemActions)
        (lib.hiPrio cosmicDesktopEntryI18nFix)
        pkgs.alacritty
        # Wayland CLI clipboard parity (wl-copy/wl-paste) for Helix and CLI tools
        # like gh; kept in the desktop layer rather than headless base/dotfiles.
        # Prefer the Rust implementation over C wl-clipboard (Principle 3).
        pkgs.wl-clipboard-rs
      ];
    };

    users.users.${config.stableos.user.name}.extraGroups = [
      "audio"
      "input"
      "video"
    ];

    # Persist desktop and laptop service state across ephemeral root boots.
    # /etc/cups is a NixOS-managed symlink; runtime printer state lives in /var/lib/cups.
    stableos.impermanence.extraDirectories = [
      "/var/lib/AccountsService"
      "/var/lib/bluetooth"
      "/var/lib/colord"
      {
        directory = "/var/lib/cosmic-greeter";
        user = "cosmic-greeter";
        group = "cosmic-greeter";
        mode = "0750";
      }
      "/var/lib/cups"
      "/var/lib/fwupd"
      "/var/lib/power-profiles-daemon"
      "/var/lib/upower"
    ];
  };
}
