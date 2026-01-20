# Katharsis

> **κάθαρσις** (Greek): purification, cleansing

macOS menu bar app that purifies external drives of AppleDouble metadata pollution.
Open-source replacement for the discontinued BlueHarvest.

## Problem

When macOS writes to exFAT/FAT32 drives, it creates hidden `._*` (AppleDouble) files to store extended attributes. These files:

- Confuse digital cameras, e-readers, and embedded devices
- Clutter your drive when viewed on Windows/Linux
- Can corrupt git repositories with "non-monotonic index" pack errors

## Features

- **Real-time monitoring** - FSEvents watches mounted volumes
- **Smart detection** - Validates AppleDouble magic bytes (`0x00051607`) to avoid false positives
- **Auto-configuration** - Configures git and VS Code to ignore these files
- **Menu bar UI** - Unobtrusive, always available
- **Safe operations** - Dry-run mode, logging, trash instead of delete

## Architecture

```
katharsis/
├── Sources/
│   ├── App/                          # SwiftUI menu bar app
│   │   ├── KatharsisApp.swift
│   │   └── StatusBarController.swift
│   ├── Core/                         # Core functionality
│   │   ├── VolumeWatcher.swift       # DiskArbitration
│   │   ├── FSEventsMonitor.swift     # Real-time file watching
│   │   ├── AppleDoubleDetector.swift # Magic byte validation
│   │   └── Cleaner.swift             # Safe deletion
│   └── Config/                       # Tool configuration
│       ├── GitConfigurator.swift
│       └── VSCodeConfigurator.swift
└── Resources/
    └── Assets.xcassets
```

## Building

### Swift Package Manager (Recommended)

Works with Command Line Tools or full Xcode:

```bash
cd katharsis
swift build
swift run katharsis
```

### Bazel

Requires **full Xcode** (not just Command Line Tools).

**Why?** `rules_swift` uses Apple's toolchain which requires Xcode for SDK paths, frameworks, and linker. There's no hermetic Swift toolchain for macOS - even custom swift.org toolchains require Xcode installed.

```bash
# Check your Xcode setup
xcode-select -p
# Should show: /Applications/Xcode.app/Contents/Developer

# If using CLT, switch to Xcode:
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer

# Build with Bazel (from monorepo root)
bazel build //katharsis:katharsis

# Use a specific Xcode version (for cache sharing)
bazel build //katharsis:katharsis --xcode_version=17C52

# Switch back to CLT if needed:
sudo xcode-select -s /Library/Developer/CommandLineTools
```

**Note:** If you only have Command Line Tools installed, use Swift PM instead - it works fine with just CLT.

#### Xcode Version Management

We lock Xcode versions for reproducible builds and cache sharing. See `//tools/platforms/BUILD.bazel` for configured versions.

To update Xcode versions:
```bash
./tools/platforms/xcode_versions.py --generate --count=3
```

#### Remote Build Execution (RBE)

For large-scale CI, you can use multi-platform RBE to run builds on Linux CI agents while executing on remote macOS executors. This is what Reddit uses for 30-54% faster builds.

See [docs/bazel-rbe.md](/docs/bazel-rbe.md) for setup instructions.

## Usage

```bash
# Run the menu bar app
katharsis

# CLI mode
katharsis clean /Volumes/MyDrive
katharsis watch /Volumes/MyDrive
katharsis config git      # Configure git for exFAT
katharsis config vscode   # Configure VS Code
```

## References

- [Apple FSEvents Programming Guide](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/)
- [DiskArbitration Framework](https://developer.apple.com/documentation/diskarbitration)
- [AppleDouble format](https://en.wikipedia.org/wiki/AppleSingle_and_AppleDouble_formats)
- [mlilley/appledouble](https://github.com/mlilley/appledouble) - Go library for magic byte detection
- [eonil/FileSystemEvents](https://github.com/eonil/FileSystemEvents) - Swift FSEvents wrapper

## License

MIT
