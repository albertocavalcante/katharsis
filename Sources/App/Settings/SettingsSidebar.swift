import SwiftUI

/// Sidebar for Settings navigation.
struct SettingsSidebar: View {
    @Binding var selection: SettingsSection?

    var body: some View {
        List(SettingsSection.allCases, selection: $selection) { section in
            NavigationLink(value: section) {
                Label(section.title, systemImage: section.systemImage)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Katharsis")
        .frame(minWidth: 180)
    }
}

struct SettingsSidebar_Previews: PreviewProvider {
    static var previews: some View {
        SettingsSidebar(selection: .constant(.general))
    }
}
