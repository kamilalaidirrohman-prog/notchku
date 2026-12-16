import Foundation

// MARK: - To-do

struct TodoItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var done = false
    var created = Date()
    var doneAt: Date?
    /// Tanggal tugasnya. Kosong (data lama) = tanggal dibuat.
    var due: Date?

    var day: Date { Calendar.current.startOfDay(for: due ?? created) }
}

final class TodoStore: ObservableObject {
    @Published var items: [TodoItem] { didSet { Storage.save(items, to: "todos.json") } }

    init() { items = Storage.loadList("todos.json", of: TodoItem.self) }

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    /// Tugas untuk satu tanggal. Kalau tanggalnya hari ini, tugas lama yang belum selesai ikut dibawa.
    func items(on day: Date) -> [TodoItem] {
        let d = Calendar.current.startOfDay(for: day)
        let isToday = d == today
        return items
            .filter { $0.day == d || (isToday && !$0.done && $0.day < d) }
            .sorted { ($0.done ? 1 : 0, $0.created) < ($1.done ? 1 : 0, $1.created) }
    }

    func pendingCount(on day: Date) -> Int {
        let d = Calendar.current.startOfDay(for: day)
        return items.filter { !$0.done && $0.day == d }.count
    }

    /// Sisa tugas sampai hari ini (termasuk yang terlambat).
    var onAdd: (() -> Void)?
    /// Dipanggil saat tugas dicentang; argumen = semua tugas hari ini sudah beres.
    var onComplete: ((Bool) -> Void)?

    var overdueCount: Int { items.filter { !$0.done && $0.day < today }.count }

    var remainingToday: Int { items.filter { !$0.done && $0.day <= today }.count }

    func add(_ title: String, on day: Date) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        items.append(TodoItem(title: t, due: Calendar.current.startOfDay(for: day)))
        onAdd?()
    }

    func toggle(_ item: TodoItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].done.toggle()
        items[i].doneAt = items[i].done ? Date() : nil
        if items[i].done { onComplete?(items(on: today).allSatisfy(\.done)) }
    }

    func remove(_ item: TodoItem) { items.removeAll { $0.id == item.id } }
}
