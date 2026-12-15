import SwiftUI
import UniformTypeIdentifiers

/// Gemeinsame Import-Aktionen (Datei wählen, Vorlage sichern)
enum ImportActions {
    @MainActor static func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .json, .plainText]
        panel.allowsMultipleSelection = true
        NSApp.activate()
        if panel.runModal() == .OK { Store.shared.importFiles(panel.urls) }
    }
}

/// Kurze Anleitung: welche Datei, wohin ziehen
struct ImportHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(t("Import a portfolio"), systemImage: "tray.and.arrow.down")
                .font(.system(size: 12, weight: .semibold))
            Text(t("Export your holdings or transactions from your broker as a CSV file and drag it onto the Tickerbird icon. Holdings and average buy prices are calculated from all buys and sells."))
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(t("Example Trade Republic: in the app tap your profile → Account statements → Transaction export, choose “All transactions” and tap Create."))
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(t("Import…")) { ImportActions.chooseFile() }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }
}
