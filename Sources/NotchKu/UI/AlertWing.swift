import SwiftUI

/// Kejadian yang ditampilin di sayap notch pas ketutup (sistem, alarm, rekap to-do).
enum SystemAlert: Equatable {
    case offline        // kabel/Wi-Fi putus
    case noInternet     // tersambung ke jaringan, tapi internet nggak jalan
    case backOnline
    case cpuHigh(Int)   // persen
    case memoryFull
    case diskLow(gb: Int, critical: Bool)
    case alarmMissed(String)  // jam alarm yang kelewat
    case alarmSnoozed(Date)   // bunyi lagi jam segini
    case tasksLeft(Int)       // rekap malam: tugas hari ini yang belum dicentang
    case agenda(String, minutes: Int)  // agenda kalender sebentar lagi
    case dueToday(String, more: Int)   // tugas dengan tenggat hari ini (+ jumlah lainnya)

    /// Peringatan yang bawa judul butuh sayap lebih lebar biar judulnya kebaca.
    var hasTitle: Bool {
        switch self {
        case .agenda, .dueToday: true
        default: false
        }
    }
}


// MARK: - Sayap peringatan (notch tertutup)

struct AlertWing: View {
    let alert: SystemAlert

    /// Keterangan pendek di belakang judul: sisa waktu agenda / jumlah tugas lain.
    private var suffix: String? {
        switch alert {
        case .agenda(_, let m): m >= 60 ? "1j" : "\(m)m"
        case .dueToday(_, let more): more > 0 ? "+\(more)" : nil
        default: nil
        }
    }

    var body: some View {
        let (icon, text, tint): (String, String, Color) = switch alert {
        case .offline: ("wifi.slash", "Offline", bad)
        case .noInternet: ("exclamationmark.icloud", "No internet", bad)
        case .backOnline: ("wifi", "Online", good)
        case .cpuHigh(let p): ("flame", "CPU \(p)%", warn)
        case .memoryFull: ("memorychip", "RAM penuh", bad)
        case .diskLow(let gb, let critical): ("internaldrive", "Sisa \(gb) GB", critical ? bad : warn)
        case .alarmMissed(let t): ("alarm", "Kelewat \(t)", bad)
        case .alarmSnoozed: ("zzz", "", warn)
        case .tasksLeft(let n): ("checklist", "\(n) belum", warn)
        case .agenda(let title, let m): ("calendar", title, m <= AgendaReminder.lastMinutes ? bad : accent)
        case .dueToday(let title, _): ("hourglass", title, warn)
        }
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .bold))
            if case .alarmSnoozed(let until) = alert {
                // Hitung mundur tunda, jalan tiap detik.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let s = max(Int(until.timeIntervalSinceNow.rounded(.up)), 0)
                    Text(String(format: "%d:%02d", s / 60, s % 60))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded)).monospacedDigit()
                }
            } else if let suffix = suffix {
                // Judul dipotong kalau kepanjangan, keterangan waktunya selalu kelihatan.
                Text(text).font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .lineLimit(1).truncationMode(.tail)
                Text(suffix).font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit().fixedSize()
            } else {
                Text(text).font(.system(size: 10.5, weight: .semibold, design: .rounded)).lineLimit(1)
            }
        }
        .foregroundStyle(tint)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 4)
    }
}
