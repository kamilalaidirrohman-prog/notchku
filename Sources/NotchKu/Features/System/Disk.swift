import AppKit

enum Disk {
    /// GB 1000-an kayak Finder; di bawah 10 GB pakai 1 desimal.
    static func gb(_ bytes: Int64) -> String {
        let v = Double(bytes) / 1e9
        return v.formatted(.number.precision(.fractionLength(v < 10 ? 1 : 0)).locale(idLocale))
    }

    static func openStorageSettings() {
        let urls = ["x-apple.systempreferences:com.apple.settings.Storage",
                    "x-apple.systempreferences:com.apple.preference.storage"]
        for s in urls {
            if let u = URL(string: s), NSWorkspace.shared.open(u) { return }
        }
    }
}
