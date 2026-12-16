import Foundation

extension Timer {
    /// Timer berulang di run loop utama. Mode `.common` biar tetap jalan walau lagi drag/scroll/menu;
    /// `tolerance` ngasih macOS ruang buat ngumpulin wakeup (hemat baterai).
    static func every(_ interval: TimeInterval, tolerance: TimeInterval = 0,
                      _ block: @escaping (Timer) -> Void) -> Timer {
        schedule(Timer(timeInterval: interval, repeats: true, block: block), tolerance: tolerance)
    }

    /// Timer sekali jalan di jam tertentu (aturan run loop sama kayak `every`).
    static func once(at date: Date, tolerance: TimeInterval = 0,
                     _ block: @escaping (Timer) -> Void) -> Timer {
        schedule(Timer(fire: date, interval: 0, repeats: false, block: block), tolerance: tolerance)
    }

    private static func schedule(_ t: Timer, tolerance: TimeInterval) -> Timer {
        t.tolerance = tolerance
        RunLoop.main.add(t, forMode: .common)
        return t
    }
}
