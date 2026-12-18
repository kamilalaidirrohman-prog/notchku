import SwiftUI

/// Warna jadwal sholat: biru lembut (beda dari WhatsApp hijau & agenda oranye).
let prayerTint = Color(red: 0.62, green: 0.72, blue: 1.0)

/// Sholat yang lagi ditampilin di sayap: `now` = udah masuk waktu, selain itu sebentar lagi.
struct PrayerPeek: Equatable {
    let name: String
    let time: Date
    let now: Bool
}

enum PrayerStyle {
    static func icon(_ name: String) -> String {
        switch name {
        case "Subuh": "sunrise.fill"
        case "Dzuhur": "sun.max.fill"
        case "Ashar": "sun.min.fill"
        case "Maghrib": "sunset.fill"
        default: "moon.stars.fill"
        }
    }

    /// Yang berikutnya disorot, yang udah lewat diredupin.
    static func ink(isNext: Bool, passed: Bool) -> Color {
        isNext ? prayerTint : passed ? Ink.tertiary : .white
    }

    /// Jadwal buat ditampilin. Habis Isya, yang berikutnya itu Subuh besok: barisnya pakai jam besok,
    /// bukan Subuh tadi pagi (dulu hitung mundurnya jadi "0m lagi" sampai tengah malam).
    static func rows(_ list: [PrayerTimes.Prayer], next: PrayerTimes.Prayer?) -> [PrayerTimes.Prayer] {
        list.map { p in if let next, next.name == p.name { next } else { p } }
    }

    static func clock(_ d: Date) -> String { d.formatted(.dateTime.hour().minute().locale(idLocale)) }
}

/// Sayap kiri: ikon sholatnya aja (sayap kiri sengaja sempit, lihat `NotchModel.leftWing`).
struct PrayerIcon: View {
    let peek: PrayerPeek
    var body: some View {
        Image(systemName: PrayerStyle.icon(peek.name))
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(peek.now ? good : prayerTint)
            .accessibilityHidden(true)
    }
}

/// Sayap kanan: nama sholat + hitung mundur ("Maghrib 10m"), atau jamnya pas udah masuk.
struct PrayerTime: View {
    let peek: PrayerPeek
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let m = Int((peek.time.timeIntervalSince(ctx.date) / 60).rounded(.up))
            HStack(spacing: 5) {
                Text(peek.name)
                Text(peek.now || m <= 0 ? PrayerStyle.clock(peek.time) : "\(m)m")
                    .monospacedDigit().opacity(0.75)
            }
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .lineLimit(1).fixedSize()
        }
        .foregroundStyle(peek.now ? good : prayerTint)
        .accessibilityLabel(peek.now ? "Masuk waktu \(peek.name)" : "\(peek.name) sebentar lagi")
    }
}

/// Kartu jadwal hari ini, muncul pas sayap sholat di-hover. Klik buat nutup.
struct PrayerCard: View {
    let prayers: [PrayerTimes.Prayer]
    let place: String?
    let highlight: String

    static let size = CGSize(width: 230, height: 180)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Jadwal sholat").font(.system(size: 12, weight: .semibold))
                Spacer()
                if let place { Text(place).font(.system(size: 11)).foregroundStyle(Ink.tertiary) }
            }
            .padding(.bottom, 6)
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                VStack(spacing: 0) {
                    ForEach(prayers) { p in
                        let isNext = p.name == highlight
                        HStack {
                            Image(systemName: PrayerStyle.icon(p.name)).font(.system(size: 10)).frame(width: 14)
                            Text(p.name)
                            Spacer()
                            Text(PrayerStyle.clock(p.time)).monospacedDigit()
                        }
                        .fontWeight(isNext ? .semibold : .regular)
                        .foregroundStyle(isNext ? prayerTint : .white.opacity(p.time < ctx.date ? 0.4 : 0.9))
                        .padding(.vertical, 5)
                        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 0.5) }
                    }
                }
            }
        }
        .wingCard(width: Self.size.width)
    }
}

/// "25m" / "1j 27m" sampai jam itu.
func prayerCountdown(to t: Date, from now: Date) -> String {
    let m = max(Int((t.timeIntervalSince(now) / 60).rounded(.up)), 0)
    return m < 60 ? "\(m)m" : (m % 60 == 0 ? "\(m / 60)j" : "\(m / 60)j \(m % 60)m")
}

// MARK: - Notch kebuka

/// Chip di baris atas: sholat berikutnya + hitung mundur. Hover → area halaman diganti jadwal lengkap.
struct PrayerChip: View {
    @EnvironmentObject var model: NotchModel
    @Environment(\.notchVisible) private var notchVisible
    @Binding var hovering: Bool

    var body: some View {
        TimelineView(liveSchedule(every: 30, visible: notchVisible)) { ctx in
            if let p = model.prayers.next(after: ctx.date) {
                HStack(spacing: 4) {
                    Image(systemName: PrayerStyle.icon(p.name)).font(.system(size: 9.5, weight: .semibold))
                    // Ringkas (ikon + jam) biar muat di sisi kanan kamera; nama & sisa waktu ada pas di-hover.
                    Text(PrayerStyle.clock(p.time)).monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(prayerTint)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(prayerTint.opacity(hovering ? 0.28 : 0.16)))
                .frame(height: 30)
                .contentShape(Rectangle())
                .fixedSize()
                .help("\(p.name) \(PrayerStyle.clock(p.time)) · \(prayerCountdown(to: p.time, from: ctx.date)) lagi")
                // Muncul ease-out 200 ms, hilang ease-in 150 ms: masuk lembut, pergi sigap.
                .onHover { h in withAnimation(h ? .easeOut(duration: 0.2) : .easeIn(duration: 0.15)) { hovering = h } }
                .accessibilityLabel("Sholat berikutnya \(p.name) jam \(PrayerStyle.clock(p.time))")
            }
        }
    }
}

/// Jadwal 5 waktu, mendatar: nutup area halaman pas chip di baris atas di-hover.
struct PrayerStrip: View {
    @EnvironmentObject var model: NotchModel
    @Environment(\.notchVisible) private var notchVisible

    var body: some View {
        TimelineView(liveSchedule(every: 60, visible: notchVisible)) { ctx in
            let next = model.prayers.next(after: ctx.date)
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Jadwal sholat") { Text(model.prayerLocation.placeName ?? "") }
                HStack(spacing: 0) {
                    ForEach(PrayerStyle.rows(model.cardPrayers, next: next)) { p in
                        let isNext = p.name == next?.name
                        VStack(spacing: 4) {
                            Image(systemName: PrayerStyle.icon(p.name)).font(.system(size: 13))
                            Text(p.name).font(.system(size: 12, weight: isNext ? .semibold : .regular))
                            Text(PrayerStyle.clock(p.time))
                                .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                            // Barisnya selalu ada (kosong kalau bukan giliran) biar kelima kolom sejajar.
                            Text(isNext ? "\(prayerCountdown(to: p.time, from: ctx.date)) lagi" : " ").font(.system(size: 11))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(PrayerStyle.ink(isNext: isNext, passed: p.time < ctx.date))
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(prayerTint.opacity(isNext ? 0.14 : 0)))
                    }
                }
            }
        }
    }
}

/// Jadwal 5 waktu, menurun: sisi kanan halaman Alarm.
struct PrayerList: View {
    @EnvironmentObject var model: NotchModel
    @Environment(\.notchVisible) private var notchVisible

    var body: some View {
        TimelineView(liveSchedule(every: 60, visible: notchVisible)) { ctx in
            let next = model.prayers.next(after: ctx.date)
            let list = PrayerStyle.rows(model.cardPrayers, next: next)
            VStack(spacing: 4) {
                SectionHeader(title: "Jadwal sholat") { Text(model.prayerLocation.placeName ?? "") }
                    .padding(.horizontal, 8)
                if list.isEmpty {
                    Empty(text: model.prayerLocation.isOff ? "Jadwal sholat dimatikan"
                          : "Lokasinya belum diketahui.\nPilih kota dari ikon NotchKu di menu bar.")
                } else {
                    ForEach(list) { p in
                        let isNext = p.name == next?.name
                        HStack(spacing: 6) {
                            Text(p.name)
                            if isNext {
                                Text("\(prayerCountdown(to: p.time, from: ctx.date)) lagi").font(.system(size: 11))
                            }
                            Spacer(minLength: 0)
                            Text(PrayerStyle.clock(p.time)).monospacedDigit()
                        }
                        .font(.system(size: 12.5, weight: isNext ? .semibold : .regular))
                        .foregroundStyle(PrayerStyle.ink(isNext: isNext, passed: p.time < ctx.date))
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(prayerTint.opacity(isNext ? 0.14 : 0)))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
