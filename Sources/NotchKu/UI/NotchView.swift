import SwiftUI
import UniformTypeIdentifiers

// MARK: - Notch

struct NotchView: View {
    @EnvironmentObject var model: NotchModel
    @State private var dropTargeted = false

    var body: some View {
        let open = model.isExpanded
        let size = open ? NotchModel.expandedSize : model.collapsedSize
        let radius: CGFloat = open ? 26 : 10
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                                           style: .continuous)
        // Sudut bawah dipotong pakai sudut-bulat biasa yang digeser ke atas (sudut atasnya di luar layar).
        // Ini dikerjain GPU; bentuk custom sebelumnya dihitung & digambar CPU di tiap frame animasi.
        let clip = RoundedRectangle(cornerRadius: radius, style: .continuous)

        // Pas ketutup & diam, nggak usah gambar apa-apa: notch fisiknya udah hitam,
        // jadi nggak ada "bekas" kotak hitam yang kelihatan pas window lewat di belakangnya.
        let idle = !open && !model.peeking && !model.isFileDragging
        let prayerGlow = model.prayer?.now == true && !open

        ZStack(alignment: .top) {
            Color.black
                .opacity(idle ? 0 : 1)
                // Ilang setelah animasi menyusut selesai; muncul seketika pas mau membesar.
                .animation(idle ? .easeOut(duration: 0.08).delay(0.24) : .linear(duration: 0), value: idle)

            if open, let ring = model.ringing {
                RingingView(ring: ring, store: model.alarms)
                    .frame(width: NotchModel.expandedSize.width, height: NotchModel.expandedSize.height)
                    .transition(.blurFade(radius: 8, scale: 0.95))
            }
            // Isi notch dibangun sekali dan disimpan; pas ketutup cuma disembunyiin
            // (sebelumnya dibangun ulang dari nol tiap kali kebuka).
            let show = open && model.ringing == nil
            ExpandedContent(notchHeight: model.notchSize.height)
                    // Isi selalu dirender seukuran penuh; bentuk notch yang membesar "membuka" isinya.
                    .frame(width: NotchModel.expandedSize.width, height: NotchModel.expandedSize.height)
                    .modifier(BlurScale(radius: show ? 0 : 8, scale: show ? 1 : 0.94, opacity: show ? 1 : 0))
                    .animation(show ? .timingCurve(0.2, 0.7, 0.2, 1, duration: 0.28).delay(0.03)
                                    : .easeIn(duration: 0.12), value: show)
                    .allowsHitTesting(show)
                    .accessibilityHidden(!show)
                    // Isi yang disembunyiin nggak boleh nangkep fokus keyboard (ketikan nyasar).
                    .disabled(!show)
                    .environment(\.notchVisible, show)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        // Robot: satu view yang sama, pindah mulus dari sayap kiri (tertutup) ke header (terbuka).
        // Nongol cuma saat notch terbuka atau lagi ngintip; selain itu ngumpet.
        .overlay(alignment: .topLeading) {
            // Dibangun sekali; pas nggak tampil cuma dikecilin & disembunyiin (timer-nya udah mati sendiri).
            // Sayap kiri lagi dipakai sholat / WhatsApp / to-do → robot ngalah dulu.
            let leftTaken = model.prayer != nil || model.whatsapp != nil || (model.todoPeek && model.alert == nil)
            let robotShown = (open || (model.peeking && !leftTaken)) && model.ringing == nil
            RobotFace(robot: model.robot, height: NotchModel.robotHeight)
                .offset(x: open ? 22 : (model.leftWing - NotchModel.robotWidth) / 2,
                        y: (model.notchSize.height - NotchModel.robotHeight) / 2)
                .scaleEffect(robotShown ? 1 : 0.3)
                .opacity(robotShown ? 1 : 0)
                .allowsHitTesting(robotShown)
                .accessibilityHidden(!robotShown)
        }
        // Sayap kiri saat ngintip: sholat, WhatsApp, atau to-do (selain itu robot).
        .overlay(alignment: .topLeading) {
            if !open && model.peeking {
                Group {
                    if let p = model.prayer {
                        PrayerIcon(peek: p)
                    } else if model.whatsapp != nil {
                        WhatsAppIcon()
                    } else if model.todoPeek && model.alert == nil {
                        Image(systemName: "checklist").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .accessibilityLabel("To-do")
                    }
                }
                .frame(width: model.leftWing, height: model.notchSize.height)
                .contentShape(Rectangle())
                .onTapGesture { if model.prayer != nil { model.endPeek() } } // klik sayap sholat = tutup
                .transition(.opacity)
            }
        }
        // Kartu "semua beres" dari rekap malam, di bawah baris notch.
        .overlay(alignment: .top) {
            if !open, let n = model.celebration {
                CelebrationCard(count: n)
                    .padding(.top, model.notchSize.height)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        // Sayap kanan saat ngintip: pasangan dari sayap kiri (jam sholat, jumlah chat, sisa tugas, dst).
        .overlay(alignment: .topTrailing) {
            if !open && model.peeking && model.celebration == nil {
                Group {
                    if let p = model.prayer {
                        PrayerTime(peek: p)
                    } else if let a = model.alert {
                        AlertWing(alert: a)
                    } else if let n = model.whatsapp {
                        WhatsAppCount(count: n)
                    } else if model.todoPeek {
                        CollapsedBadge(todos: model.todos)
                    } else if let icon = model.eventIcon {
                        Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                }
                .frame(width: model.rightWing, height: model.notchSize.height)
                .transition(.opacity)
            }
        }
        .padding(.top, radius)
        .clipShape(clip)
        .padding(.top, -radius)
        // Lagi nyeret file: pinggiran notch nyala oranye, makin terang kalau kursor udah di atasnya.
        // Cuma dibikin selama nyeret (sebelumnya selalu ada, cuma transparan).
        .overlay {
            if model.isFileDragging {
                shape.strokeBorder(accent.opacity(dropTargeted ? 0.9 : 0.45), lineWidth: dropTargeted ? 2 : 1.2)
            }
        }
        .shadow(color: accent.opacity(model.isFileDragging ? (dropTargeted ? 0.5 : 0.25) : 0),
                radius: model.isFileDragging ? 18 : 0)
        .animation(.smooth(duration: 0.25), value: dropTargeted)
        .shadow(color: .black.opacity(open ? 0.55 : 0), radius: open ? 20 : 0, y: open ? 10 : 0)
        // Masuk waktu sholat: notch berpendar hijau lembut.
        // Di luar waktu itu radius 0: bayangan transparan pun tetap ngeblur notch tiap frame animasi.
        .shadow(color: good.opacity(prayerGlow ? 0.55 : 0), radius: prayerGlow ? 10 : 0)
        // Kursor di atas sayap sholat: kartu jadwal hari ini. Klik sayap/kartu = tutup.
        .overlay(alignment: .topLeading) {
            if !open, model.prayerHover, let p = model.prayer {
                PrayerCard(prayers: model.cardPrayers,
                           place: model.prayerLocation.placeName, highlight: p.name)
                    .offset(y: model.notchSize.height + 6)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                    .onTapGesture { model.endPeek() }
            }
        }
        // Kursor di atas sayap WhatsApp: kartu log muncul di bawahnya (di luar bentuk notch).
        .overlay(alignment: .topLeading) {
            if !open && model.whatsappHover {
                WhatsAppLogCard(log: model.whatsappWatcher.log, chats: model.whatsappChats,
                                unread: model.whatsapp ?? 0)
                    .offset(y: model.notchSize.height + 6)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
            }
        }
        // Lagi nyeret file ke notch → pindah ke halaman Shelf.
        .onChange(of: dropTargeted) { _, targeted in
            if targeted { model.go(to: 1) }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            loadURLs(providers) { url in withAnimation(.smooth) { model.shelf.add(url) } }
            return true
        }
        // Sayap kiri sempit, kanan lebar: geser (transform, bukan layout) biar tengahnya tetap di notch fisik.
        .offset(x: open ? 0 : model.wingShift)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .symbolEffectsRemoved(Motion.reduced)
        .transaction { t in
            guard Motion.reduced else { return }
            t.animation = nil
            t.disablesAnimations = true
        }
    }
}

private struct BlurScale: ViewModifier {
    var radius: CGFloat
    var scale: CGFloat
    var opacity: Double
    func body(content: Content) -> some View {
        content.blur(radius: radius).scaleEffect(scale, anchor: .top).opacity(opacity)
    }
}

extension AnyTransition {
    static func blurFade(radius: CGFloat, scale: CGFloat) -> AnyTransition {
        .modifier(active: BlurScale(radius: radius, scale: scale, opacity: 0),
                  identity: BlurScale(radius: 0, scale: 1, opacity: 1))
    }
}
