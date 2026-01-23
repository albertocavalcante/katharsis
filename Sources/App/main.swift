import Foundation

// Entry point dispatcher: CLI vs GUI mode
//
// If command-line arguments are provided (excluding macOS launch args),
// run in CLI mode with ArgumentParser. Otherwise, launch the GUI app.

let args = CommandLine.arguments

// Check if we have CLI arguments
// macOS passes arguments like -NSDocumentRevisionsDebugMode when launching from Xcode
// or Finder, so we filter those out
let cliArgs = args.dropFirst().filter { arg in
    !arg.hasPrefix("-NS") &&
        !arg.hasPrefix("-Apple") &&
        arg != "-psn" // Process serial number from Finder
}

if !cliArgs.isEmpty {
    // CLI mode
    KatharsisCLI.main()
} else {
    // GUI mode
    KatharsisApp.main()
}
