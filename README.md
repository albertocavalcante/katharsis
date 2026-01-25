# Katharsis

> **κάθαρσις** (Greek): purification, cleansing

macOS menu bar app that purifies external drives of AppleDouble metadata pollution.
Open-source replacement for the discontinued BlueHarvest.

## Installation

```bash
brew tap albertocavalcante/tap
brew install katharsis
```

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

## Building from Source

```bash
swift build -c release
```

## License

MIT
