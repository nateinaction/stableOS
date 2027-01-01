{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.stableos;
in
{
  options.stableos = {
    timeZone = lib.mkOption {
      type = lib.types.str;
      default = "UTC";
      description = "System time zone.";
    };

    locale = lib.mkOption {
      type = lib.types.str;
      default = "en_US.UTF-8";
      description = "Default system locale.";
    };

    preferredLanguages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "es_US"
        "es"
        "en_US"
        "en"
      ];
      description = "Ordered gettext/desktop LANGUAGE fallback list (colon-joined into i18n.extraLocaleSettings.LANGUAGE).";
    };

    nixpkgs = {
      allowedUnfreePackages = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Explicit allowlist of unfree package names permitted by stableOS modules.";
      };

      allowedInsecurePackages = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Explicit allowlist of insecure package names (matched by lib.getName) permitted by stableOS modules.";
      };
    };

    user = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "user";
        description = "Primary non-root user account.";
      };

      hashedPasswordFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default =
          if cfg.impermanence.enable then
            "${cfg.impermanence.persistPath}/passwords/${cfg.user.name}"
          else
            null;
        defaultText = lib.literalExpression ''
          if config.stableos.impermanence.enable then
            "''${config.stableos.impermanence.persistPath}/passwords/''${config.stableos.user.name}"
          else
            null
        '';
        description = "Path to a mkpasswd-generated password hash file (persisted across ephemeral root boots).";
      };

      authorizedKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "SSH public keys authorized for the primary user.";
      };
    };
  };

  config = {
    nixpkgs.config = lib.mkMerge [
      (lib.mkIf (cfg.nixpkgs.allowedUnfreePackages != [ ]) {
        allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) cfg.nixpkgs.allowedUnfreePackages;
      })
      (lib.mkIf (cfg.nixpkgs.allowedInsecurePackages != [ ]) {
        allowInsecurePredicate = pkg: builtins.elem (lib.getName pkg) cfg.nixpkgs.allowedInsecurePackages;
      })
    ];

    nix = {
      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        trusted-users = [
          "root"
          "@wheel"
        ];
        auto-optimise-store = lib.mkDefault true;
        max-jobs = lib.mkDefault "auto";
      };
    };

    # Keep Nix build trees off the ephemeral tmpfs root so compiling
    # out-of-tree kernel modules or large derivations does not hit ENOSPC.
    systemd = {
      tmpfiles.rules = [
        "d /nix/tmp 0755 root root 7d"
      ];
      services.nix-daemon.environment.TMPDIR = "/nix/tmp";
    };

    # Compressed in-RAM swap avoids OOM during flake evaluation and local builds
    # on 8 GiB hosts without requiring a dedicated swap partition.
    zramSwap.enable = lib.mkDefault true;

    boot = {
      loader = {
        systemd-boot = {
          enable = lib.mkDefault true;
          configurationLimit = lib.mkDefault 10;
        };
        efi.canTouchEfiVariables = lib.mkDefault true;
      };
      tmp.cleanOnBoot = true;
    };

    time.timeZone = lib.mkDefault cfg.timeZone;
    i18n = {
      defaultLocale = lib.mkDefault cfg.locale;
      extraLocaleSettings = lib.mkIf (cfg.preferredLanguages != [ ]) {
        LANGUAGE = lib.concatStringsSep ":" cfg.preferredLanguages;
      };
    };

    # Universal Caps Lock -> Escape remapping across every stableOS host
    # (early-boot LUKS console, server TTYs, and desktop sessions; ADR 0024).
    services.xserver.xkb = {
      layout = lib.mkDefault "us";
      options = lib.mkDefault "caps:escape";
    };
    console = {
      useXkbConfig = lib.mkDefault true;
      earlySetup = lib.mkDefault true;
    };

    networking = {
      networkmanager.enable = lib.mkDefault true;
      firewall.enable = lib.mkDefault true;
    };

    # Ref: ADR 0012 (fish), ADR 0023 (direnv + nix-direnv)
    programs = {
      fish = {
        enable = true;
        interactiveShellInit = ''
          set -g fish_greeting
        '';
      };
      direnv = {
        enable = true;
        nix-direnv.enable = true;
        # Nix devShell evaluation regularly exceeds direnv's 5s default; disable
        # the "taking a while to execute" warning (0s disables it in direnv.toml).
        settings.global.warn_timeout = lib.mkDefault "0s";
      };
      git.enable = true;
    };

    # Ref: ADR 0014 (helix), ADR 0019 / ADR 0022 (uutils-coreutils-noprefix)
    environment = {
      systemPackages = [
        (lib.hiPrio pkgs.uutils-coreutils-noprefix)
        pkgs.curl
        pkgs.helix
        pkgs.pciutils
        pkgs.usbutils
      ];
      variables.EDITOR = "hx";
    };

    # Keep user definitions declarative when root is ephemeral so passwords
    # cannot silently disappear on reboot.
    users = {
      defaultUserShell = lib.mkOverride 900 pkgs.fish;
      mutableUsers = lib.mkDefault (!cfg.impermanence.enable);
      users.${cfg.user.name} = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
        ]
        ++ lib.optional config.networking.networkmanager.enable "networkmanager";
        openssh.authorizedKeys.keys = cfg.user.authorizedKeys;
      }
      // lib.optionalAttrs (cfg.user.hashedPasswordFile != null) {
        inherit (cfg.user) hashedPasswordFile;
      };
    };

    # Ephemeral tmpfs root wipes /var/db/sudo/lectured on every boot; suppress
    # the first-run sudo lecture banner so it does not repeat after every reboot.
    security.sudo.extraConfig = "Defaults lecture = never";

    hardware = {
      enableRedistributableFirmware = lib.mkDefault true;
      cpu = {
        intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
        amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
      };
    };

    system.stateVersion = lib.mkDefault "26.11";
  };
}
