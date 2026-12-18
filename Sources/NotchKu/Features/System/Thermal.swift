import Foundation
import IOKit

// Suhu chip Mac (Apple Silicon). Apple nggak nyediain jalur resmi buat ini; sensornya dibaca lewat
// IOHIDEventSystem, sama kayak app monitoring lain (Stats, iStat). Nggak butuh izin & nggak pakai internet.
// Kalau sensornya nggak ketemu (Mac Intel, atau macOS nanti nutup jalurnya), hasilnya nil dan
// angkanya cuma disembunyiin.

@_silgen_name("IOHIDEventSystemClientCreate")
private func IOHIDEventSystemClientCreate(_ allocator: CFAllocator?) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDEventSystemClientSetMatching")
private func IOHIDEventSystemClientSetMatching(_ client: CFTypeRef, _ matching: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices")
private func IOHIDEventSystemClientCopyServices(_ client: CFTypeRef) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty")
private func IOHIDServiceClientCopyProperty(_ service: CFTypeRef, _ key: CFString) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDServiceClientCopyEvent")
private func IOHIDServiceClientCopyEvent(_ service: CFTypeRef, _ type: Int64, _ options: Int32, _ timestamp: Int64) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDEventGetFloatValue")
private func IOHIDEventGetFloatValue(_ event: CFTypeRef, _ field: Int32) -> Double

final class ThermalSensors {
    private static let temperatureEvent: Int64 = 15
    private var client: CFTypeRef?
    /// Sensor die CPU ("PMU tdie…"), dicari sekali aja.
    private var sensors: [CFTypeRef]?

    /// Suhu chip terpanas saat ini (°C), nil kalau nggak kebaca.
    func read() -> Double? {
        if sensors == nil { sensors = findSensors() }
        let values = (sensors ?? []).compactMap { s -> Double? in
            guard let e = IOHIDServiceClientCopyEvent(s, Self.temperatureEvent, 0, 0)?.takeRetainedValue() else { return nil }
            return IOHIDEventGetFloatValue(e, Int32(Self.temperatureEvent << 16))
        }
        return Self.chipTemperature(values)
    }

    /// Nilai sensor yang masuk akal aja (beberapa sensor kadang ngasih minus / angka ngaco).
    static func chipTemperature(_ values: [Double]) -> Double? {
        values.filter { (5...130).contains($0) }.max()
    }

    static func isDieSensor(_ name: String) -> Bool {
        name.hasPrefix("PMU") && name.contains("tdie")
    }

    private func findSensors() -> [CFTypeRef] {
        guard let c = IOHIDEventSystemClientCreate(kCFAllocatorDefault)?.takeRetainedValue() else { return [] }
        client = c
        // Halaman sensor suhu milik Apple: usage page 0xff00, usage 5.
        _ = IOHIDEventSystemClientSetMatching(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let all = (IOHIDEventSystemClientCopyServices(c)?.takeRetainedValue() as? [CFTypeRef]) ?? []
        return all.filter { s in
            let name = IOHIDServiceClientCopyProperty(s, "Product" as CFString)?.takeRetainedValue() as? String
            return name.map(Self.isDieSensor) ?? false
        }
    }
}
