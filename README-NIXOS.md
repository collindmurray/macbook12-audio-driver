# MacBook 12" Audio Driver for NixOS

This is a NixOS configuration for the MacBook 12" audio driver that supports the Cirrus Logic CS420x chip.

## Installation

### Option 1: Using Flakes (Recommended)

If you're using Nix Flakes, add this to your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    macbook12-audio.url = "path:/path/to/macbook12-audio-driver";
  };

  outputs = { self, nixpkgs, macbook12-audio }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      modules = [
        macbook12-audio.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

Then enable it in your `configuration.nix`:

```nix
{
  hardware.macbook12-audio.enable = true;
}
```

### Option 2: Using NixOS Module (Non-Flakes)

1. Copy `nixos-module.nix` to your NixOS configuration directory (e.g., `/etc/nixos/`)

2. Import it in your `configuration.nix`:

```nix
{
  imports = [
    ./nixos-module.nix
  ];

  hardware.macbook12-audio.enable = true;
}
```

3. Rebuild your system:

```bash
sudo nixos-rebuild switch
```

### Option 3: Direct Package Installation

You can also build and install the package directly:

```nix
{
  boot.extraModulePackages = [
    (pkgs.callPackage /path/to/macbook12-audio-driver/default.nix {
      kernel = config.boot.kernelPackages.kernel;
    })
  ];
}
```

## Supported Systems

- MacBook9,1 (2016)
- MacBook10,1 (2017)

**Note**: MacBook8,1 (2015) is not supported.

## Kernel Requirements

- Linux kernel >= 5.0

The module automatically handles kernel version-specific patches for:
- Kernel 6.17+: Uses new codec structure with `.remove` callback
- Kernel 6.12-6.16: Uses `hda_quirk` instead of `snd_pci_quirk`
- Kernel < 5.6: Uses `timespec` instead of `timespec64`

## Troubleshooting

After installation, verify the module is loaded:

```bash
lsmod | grep snd-hda-codec
```

If the module isn't loading automatically, you can manually load it:

```bash
sudo modprobe snd-hda-codec-cs420x
# or for older kernels
sudo modprobe snd-hda-codec-cirrus
```

Check kernel messages for any errors:

```bash
dmesg | grep -i audio
dmesg | grep -i cirrus
```

## Build Requirements

**Note**: This module requires network access during the build phase to download kernel sources from kernel.org. The build will:
1. Try to download the full kernel version (e.g., `6.1.23`)
2. Fall back to the short version (e.g., `6.1`) if the full version is not available

If you're building in a restricted environment, you may need to:
- Enable network access for the build
- Or pre-fetch kernel sources and modify the derivation to use local sources

## Differences from Original Script

The NixOS version:
- Automatically handles kernel version detection
- Downloads kernel sources during build (with fallback logic)
- Builds the module as part of the NixOS build process
- Integrates with NixOS's module system
- No need for manual kernel source downloads or DKMS
- Automatically loads the appropriate module based on kernel version

