import SwiftUI
import AppKit

// MARK: - Halaman 4: Sistem

/// Empat kartu: angka utamanya selalu kelihatan, rinciannya gantiin bar pas kartunya di-hover.
struct SystemPage: View {
    @ObservedObject var system: SystemStore

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) { cpuCard; memoryCard }
            HStack(spacing: 8) { networkCard; diskCard }
        }
    }

    private var cpuCard: some View {
        let (label, tint): (String, Color) = system.cpu >= 0.85 ? ("berat", bad) : system.cpu >= 0.6 ? ("sibuk", warn) : ("santai", good)
        return SysCard(title: "CPU", status: label, tint: tint) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                BigNumber("\(Int((system.cpu * 100).rounded()))%", unit: "terpakai")
                Spacer(minLength: 4)
                if let t = system.temperature { ChipTemperature(celsius: t) }
            }
        } resting: {
            Meter(value: system.cpu, tint: tint)
        } detail: {
            Text(system.topProcess.map { "\($0.name) \(Int($0.percent.rounded()))% · \(system.coreCount) core" } ?? "\(system.coreCount) core")
                .truncationMode(.middle)
        }
        .help("Proses yang paling banyak pakai CPU dihitung per core, kayak Activity Monitor. \"(sistem)\" = layanan bawaan macOS. Suhu = bagian chip yang paling panas.")
    }

    // Warnanya ikut tekanan memori dari macOS, bukan angka terpakainya.
    private var memoryCard: some View {
        let frac = system.memTotal > 0 ? Double(system.memUsed) / Double(system.memTotal) : 0
        let (label, tint): (String, Color) = switch system.pressure {
        case .normal: ("normal", good)
        case .warning: ("sedang", warn)
        case .critical: ("tinggi", bad)
        }
        return SysCard(title: "RAM", status: label, tint: tint) {
            BigNumber(SystemStore.gigabytes(system.memUsed), unit: "dari \(SystemStore.gigabytes(system.memTotal)) GB")
        } resting: {
            Meter(value: frac, tint: tint)
        } detail: {
            Text("Swap \(SystemStore.gigabytes(system.swapUsed)) GB")
        }
        .help("Statusnya tekanan memori dari macOS. Normal = aman, walaupun angka terpakainya tinggi.")
    }

    private var networkCard: some View {
        let (status, tint): (String, Color) =
            !system.linkUp ? ("offline", bad)
            : !system.internetOK ? ("nggak ada internet", bad)
            : ("online", good)
        return SysCard(title: "Jaringan", status: status, tint: tint) {
            HStack(spacing: 12) {
                speed("arrow.down", system.downBps)
                speed("arrow.up", system.upBps)
            }
        } resting: {
            Text(system.latencyMs.map { "Latensi \($0) ms" } ?? (system.linkUp ? "Ngecek latensi" : "Nggak tersambung"))
                .monospacedDigit()
        } detail: {
            Text([system.interfaceName, system.localIP].compactMap { $0 }.joined(separator: " · "))
                .textSelection(.enabled)
        }
        .help("Latensi = waktu nyambung ke 1.1.1.1 (Cloudflare), atau captive.apple.com kalau diblokir")
    }

    private var diskCard: some View {
        let total = max(system.diskTotal, 1)
        let tint: Color = switch SystemStore.diskLevel(available: system.diskAvailable) {
        case .critical: bad
        case .low: warn
        case .ok: system.diskAvailable < SystemStore.diskBarWarnBytes ? warn : good
        }
        return Button { Disk.openStorageSettings() } label: {
            SysCard(title: "Disk", status: tint == good ? "lega" : tint == warn ? "menipis" : "hampir penuh", tint: tint) {
                BigNumber(Disk.gb(system.diskAvailable), unit: "GB sisa dari \(Disk.gb(system.diskTotal)) GB")
            } resting: {
                Meter(value: Double(total - system.diskAvailable) / Double(total), tint: tint)
            } detail: {
                Text("Klik buat buka Penyimpanan")
            }
        }
        .buttonStyle(NotchButtonStyle(radius: 10))
        .help("Buka Pengaturan › Penyimpanan buat lihat apa yang makan tempat")
    }

    private func speed(_ icon: String, _ bps: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.secondary)
            Text("\(SystemStore.bytes(bps))/s")
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .fixedSize()
    }
}

private struct SysCard<Value: View, Resting: View, Detail: View>: View {
    let title: String
    let status: String
    let tint: Color
    @ViewBuilder let value: Value
    @ViewBuilder let resting: Resting
    @ViewBuilder let detail: Detail
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).foregroundStyle(Ink.secondary)
                Spacer(minLength: 4)
                Text(status).foregroundStyle(tint)
            }
            .font(.system(size: 11.5, weight: .medium))
            Spacer(minLength: 0)
            value.frame(height: 24)
            Spacer(minLength: 0)
            // Tingginya tetap, jadi tukar isi nggak ngegeser apa pun.
            ZStack(alignment: .leading) {
                resting.opacity(hovering ? 0 : 1)
                detail.opacity(hovering ? 1 : 0)
            }
            .font(.system(size: 11))
            .foregroundStyle(Ink.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 14)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.hover) { hovering = h } }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["NOTCHKU_SYSDETAIL"] == "1" { hovering = true } }
        #endif
    }
}

/// Suhu chip di kanan persen CPU. Warnanya ikut panasnya: hijau adem, oranye hangat, merah panas.
private struct ChipTemperature: View {
    let celsius: Double

    var body: some View {
        let (tint, word): (Color, String) = celsius >= 90 ? (bad, "panas") : celsius >= 70 ? (warn, "hangat") : (good, "adem")
        HStack(spacing: 2) {
            Image(systemName: "thermometer.medium").font(.system(size: 11, weight: .semibold))
            Text("\(Int(celsius.rounded()))°C")
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(tint)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Suhu chip \(Int(celsius.rounded())) derajat, \(word)")
    }
}

private struct BigNumber: View {
    let number: String
    let unit: String
    init(_ number: String, unit: String) { self.number = number; self.unit = unit }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(number)
                .font(.system(size: 20, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(unit).font(.system(size: 11.5)).foregroundStyle(Ink.secondary)
        }
        .lineLimit(1)
    }
}

private struct Meter: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(tint).frame(width: max(g.size.width * min(max(value, 0), 1), 5))
            }
        }
        .frame(height: 5)
        .animation(.smooth(duration: 0.6), value: value)
    }
}

// MARK: - Header halaman Sistem

struct SystemHeaderTitle: View {
    @Environment(\.notchVisible) private var notchVisible
    var body: some View {
        TimelineView(liveSchedule(every: 60, visible: notchVisible)) { _ in
            HStack(spacing: 6) {
                Text("Sistem").font(.system(size: 13, weight: .semibold))
                Text("nyala \(SystemStore.uptime())")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.secondary)
                    .help("Lama Mac nyala sejak terakhir restart")
            }
        }
    }
}
