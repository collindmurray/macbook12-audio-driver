{ lib, stdenv, fetchurl, wget, kernel }:

let
  # Extract kernel version components
  kernelVersion = lib.versions.majorMinor kernel.modDirVersion;
  versionParts = lib.splitString "." kernelVersion;
  majorVersion = lib.toInt (lib.head versionParts);
  minorVersion = lib.toInt (lib.elemAt versionParts 1);
  majorMinor = majorVersion * 10 + minorVersion;

  # Determine which Makefile and structure to use
  useNewStructure = majorVersion > 6 || (majorVersion == 6 && minorVersion >= 17);
  makefileName = if useNewStructure then "Makefile_cs420x" else "Makefile_cirrus";
  moduleName = if useNewStructure then "snd-hda-codec-cs420x" else "snd-hda-codec-cirrus";
  
  # Get kernel version for source download
  kernelVersionFull = kernel.modDirVersion;
  kernelMajor = lib.versions.major kernelVersionFull;
  kernelVersionShort = lib.versions.majorMinor kernelVersionFull;
  
  # Try to use kernel sources from kernel package if available
  # Otherwise, we'll download in build phase (requires impure evaluation or fixed hashes)
  useKernelSrc = kernel ? src;

  # Determine build directory structure
  hdaDir = if useNewStructure then "build/hda/codecs/cirrus" else "build/hda";
  tarStripComponents = if useNewStructure then 2 else 3;
  tarPath = if useNewStructure then "linux-${kernelVersionFull}/sound/hda" else "linux-${kernelVersionFull}/sound/pci/hda";
  
  # Build condition strings for bash
  useNewStructureStr = if useNewStructure then "true" else "false";
  needsRemovePatch = if (majorVersion > 6 || (majorVersion == 6 && minorVersion >= 17)) then "true" else "false";
  needsHdaQuirkPatch = if (majorVersion == 6 && minorVersion >= 12 && minorVersion < 17) then "true" else "false";
  needsPciQuirkPatch = if (majorVersion == 6 && minorVersion <= 11) then "true" else "false";
  needsTimespecPatch = if (majorMinor < 56) then "true" else "false";
in

stdenv.mkDerivation rec {
  pname = "macbook12-audio-driver";
  version = "0.1";

  src = ./.;

  nativeBuildInputs = kernel.moduleBuildDependencies ++ [ wget ];
  
  # Note: This requires network access during build or pre-fetched kernel sources
  # For a more reproducible build, consider using fetchurl with fixed hashes

  buildPhase = ''
    runHook preBuild

    # Create build directory
    mkdir -p build

    # Try to use kernel sources from kernel package first (if available)
    actualKernelVersion="${kernelVersionFull}"
    extracted=false
    
    ${if kernel ? src then ''
      if [ -d "${toString kernel.src}" ]; then
        echo "Using kernel sources from kernel package..."
        kernelSrcDir="${toString kernel.src}"
        if [ ${useNewStructureStr} = "true" ]; then
          if [ -d "$kernelSrcDir/sound/hda" ]; then
            cp -r "$kernelSrcDir/sound/hda" build/
            extracted=true
          fi
        else
          if [ -d "$kernelSrcDir/sound/pci/hda" ]; then
            cp -r "$kernelSrcDir/sound/pci/hda" build/hda
            extracted=true
          fi
        fi
      fi
    '' else ''}

    # If kernel package sources not available, download from kernel.org
    if [ "$extracted" = "false" ]; then
      echo "Downloading kernel sources from kernel.org..."
      kernelTarball=""
      
      # Try full version first
      if wget -c "https://cdn.kernel.org/pub/linux/kernel/v${kernelMajor}.x/linux-${kernelVersionFull}.tar.xz" -O "build/linux-${kernelVersionFull}.tar.xz" 2>/dev/null; then
        kernelTarball="build/linux-${kernelVersionFull}.tar.xz"
        echo "Downloaded full version: ${kernelVersionFull}"
      # Fallback to short version
      elif wget -c "https://cdn.kernel.org/pub/linux/kernel/v${kernelMajor}.x/linux-${kernelVersionShort}.tar.xz" -O "build/linux-${kernelVersionShort}.tar.xz" 2>/dev/null; then
        kernelTarball="build/linux-${kernelVersionShort}.tar.xz"
        actualKernelVersion="${kernelVersionShort}"
        echo "Downloaded short version: ${kernelVersionShort}"
      else
        echo "Failed to download kernel sources. Please ensure network access is available."
        echo "Alternatively, ensure your kernel package includes source files."
        exit 1
      fi

      # Extract kernel sources
      echo "Extracting kernel sources from $kernelTarball..."
      tar --strip-components=${toString tarStripComponents} -xf "$kernelTarball" --directory=build/ "linux-${actualKernelVersion}/${if useNewStructure then "sound/hda" else "sound/pci/hda"}"
    fi

    # Backup original files and apply patches
    if [ ${useNewStructureStr} = "true" ]; then
      echo "Using new structure (kernel >= 6.17)"
      mv $hdaDir/Makefile $hdaDir/Makefile.orig 2>/dev/null || true
      mv $hdaDir/cs420x.c $hdaDir/cs420x.c.orig 2>/dev/null || true
      cp patch_cirrus/cs420x.c patch_cirrus/patch_cirrus_a1534_setup.h patch_cirrus/patch_cirrus_a1534_pcm.h $hdaDir/
      cp patch_cirrus/${makefileName} $hdaDir/Makefile
    else
      echo "Using old structure (kernel < 6.17)"
      mv $hdaDir/Makefile $hdaDir/Makefile.orig 2>/dev/null || true
      mv $hdaDir/patch_cirrus.c $hdaDir/patch_cirrus.c.orig 2>/dev/null || true
      cp patch_cirrus/patch_cirrus.c patch_cirrus/patch_cirrus_a1534_setup.h patch_cirrus/patch_cirrus_a1534_pcm.h $hdaDir/
      cp patch_cirrus/${makefileName} $hdaDir/Makefile
    fi

    # Apply kernel version-specific patches
    if [ ${needsRemovePatch} = "true" ]; then
      echo "Applying patch: .free -> .remove for kernel >= 6.17"
      sed -i 's/\.free/.remove/' $hdaDir/patch_cirrus_a1534_pcm.h
    fi

    if [ ${needsHdaQuirkPatch} = "true" ]; then
      echo "Applying patch: snd_pci_quirk -> hda_quirk for kernel 6.12-6.16"
      sed -i 's/snd_pci_quirk/hda_quirk/g' $hdaDir/patch_cirrus.c
      sed -i 's/SND_PCI_QUIRK\b/HDA_CODEC_QUIRK/g' $hdaDir/patch_cirrus.c
    fi

    if [ ${needsPciQuirkPatch} = "true" ]; then
      echo "Applying patch: hda_quirk -> snd_pci_quirk for kernel <= 6.11"
      sed -i 's/hda_quirk/snd_pci_quirk/g' $hdaDir/patch_cirrus.c
    fi

    if [ ${needsTimespecPatch} = "true" ]; then
      echo "Applying patch: timespec64 -> timespec for kernel < 5.6"
      sed -i 's/timespec64/timespec/g' $hdaDir/patch_cirrus.c
      sed -i 's/timespec64/timespec/g' $hdaDir/patch_cirrus_a1534_pcm.h
      sed -i 's/ktime_get_real_ts64/getnstimeofday/g' $hdaDir/patch_cirrus_a1534_pcm.h
    fi

    # Build the module
    echo "Building kernel module..."
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
      M=$(pwd)/${hdaDir} \
      modules

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/modules/${kernel.modDirVersion}/extra

    # Install the module
    if [ ${useNewStructureStr} = "true" ]; then
      cp $hdaDir/${moduleName}.ko $out/lib/modules/${kernel.modDirVersion}/extra/
    else
      cp $hdaDir/${moduleName}.ko $out/lib/modules/${kernel.modDirVersion}/extra/
    fi

    runHook postInstall
  '';

  # Make it a kernel module
  hardeningDisable = [ "pic" "format" ];
  makeFlags = [ "KERNELRELEASE=${kernel.modDirVersion}" ];
  KERNELRELEASE = kernel.modDirVersion;

  meta = with lib; {
    description = "Audio driver for 12\" MacBook (2016-2017) with Cirrus Logic CS420x chip";
    homepage = "https://github.com/leifliddy/macbook12-audio-driver";
    license = licenses.gpl2Only;
    maintainers = [ ];
    platforms = platforms.linux;
    broken = kernel.kernelOlder "5.0";
  };
}

