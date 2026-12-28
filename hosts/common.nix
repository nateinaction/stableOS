{
  config,
  ...
}:
{
  # Track this repository for automatic staged upgrades on in-repo hosts only.
  # External downstream flakes leave stableos.updates.flake unset by default so
  # they do not accidentally switch onto upstream host definitions.
  stableos.updates.flake = "github:nateinaction/stableOS#${config.networking.hostName}";
}
