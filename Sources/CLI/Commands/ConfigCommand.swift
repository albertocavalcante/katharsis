import ArgumentParser
import Foundation

/// Command to configure tools for exFAT/FAT32 compatibility.
struct ConfigCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "config",
        abstract: "Configure tools for exFAT/FAT32 compatibility",
        discussion: """
        Sets up git and VS Code to properly handle exFAT/FAT32 filesystems
        by ignoring AppleDouble files and other macOS metadata.
        """,
        subcommands: [
            ConfigGit.self,
            ConfigVSCode.self,
            ConfigAll.self,
        ],
        defaultSubcommand: ConfigAll.self
    )
}

/// Configure git for exFAT compatibility.
struct ConfigGit: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "git",
        abstract: "Configure git to ignore AppleDouble files"
    )

    func run() throws {
        print("Configuring git for exFAT compatibility...")

        if GitConfigurator.configure() {
            print("Git configured successfully.")
            print("")
            print("Created:")
            print("  ~/.gitconfig-exfat")
            print("  ~/.gitignore-exfat")
            print("")
            print("To enable globally, add to your ~/.gitconfig:")
            print("  [include]")
            print("    path = ~/.gitconfig-exfat")
        } else {
            print("Failed to configure git.")
            throw ExitCode.failure
        }
    }
}

/// Configure VS Code for exFAT compatibility.
struct ConfigVSCode: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "vscode",
        abstract: "Configure VS Code to hide AppleDouble files"
    )

    func run() throws {
        print("Configuring VS Code for exFAT compatibility...")

        if VSCodeConfigurator.configure() {
            print("VS Code configured successfully.")
            print("")
            print("AppleDouble files (._*) will now be hidden in the file explorer.")
        } else {
            print("Failed to configure VS Code.")
            print("(VS Code settings file may not exist yet - open VS Code first)")
            throw ExitCode.failure
        }
    }
}

/// Configure all supported tools.
struct ConfigAll: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "all",
        abstract: "Configure all supported tools (git, VS Code)"
    )

    func run() throws {
        print("Configuring all tools for exFAT compatibility...")
        print("")

        var hasFailure = false

        // Git
        print("Git:")
        if GitConfigurator.configure() {
            print("  Configured successfully")
        } else {
            print("  Failed to configure")
            hasFailure = true
        }

        print("")

        // VS Code
        print("VS Code:")
        if VSCodeConfigurator.configure() {
            print("  Configured successfully")
        } else {
            print("  Failed to configure (may need to open VS Code first)")
            // Don't treat VS Code failure as fatal
        }

        print("")
        print("Done.")

        if hasFailure {
            throw ExitCode.failure
        }
    }
}
