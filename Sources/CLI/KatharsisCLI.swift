import ArgumentParser
import Foundation

/// Root command for the Katharsis CLI.
struct KatharsisCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "katharsis",
        abstract: "Purify your filesystem of AppleDouble pollution",
        discussion: """
        Katharsis cleans AppleDouble (._*) files that macOS creates on non-HFS+ volumes.
        These files can corrupt git repositories, confuse external devices, and clutter
        your drives when viewed on Windows/Linux.

        Examples:
          katharsis fix ~/dev/my-repo        Fix a corrupted git repository
          katharsis fix --all ~/dev/         Fix all git repos in a workspace
          katharsis scan ~/dev/              Scan for repos with issues
          katharsis clean /Volumes/USB       Clean AppleDouble from a volume
          katharsis protect /Volumes/T9/repo Install git hooks for auto-protection
          katharsis watch /Volumes/T9        Watch a path and clean in real-time
          katharsis config git               Configure git for exFAT drives
        """,
        version: "1.0.0",
        subcommands: [
            FixCommand.self,
            ScanCommand.self,
            CleanCommand.self,
            ProtectCommand.self,
            WatchCommand.self,
            ConfigCommand.self,
        ],
        defaultSubcommand: nil
    )
}
