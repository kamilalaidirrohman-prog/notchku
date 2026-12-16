import AppKit

// Seret file dari mana aja → notch kebuka otomatis buat naro file di Shelf.
extension AppDelegate {
    // MARK: - Seret file → notch kebuka otomatis

    func startDragPolling() {
        guard dragTimer == nil, !locked else { return }
        idleDragCount = dragPasteboard.changeCount
        dragTimer = .every(0.05) { [weak self] _ in self?.pollFileDrag() }
        pollFileDrag()
    }

    private func pollFileDrag() {
        let down = NSEvent.pressedMouseButtons & 1 != 0
        if !down {
            // Tombol dilepas: drag selesai (entah di-drop ke notch atau batal). Polling berhenti.
            if fileDragActive { endFileDrag() }
            idleDragCount = dragPasteboard.changeCount
            mouseWasDown = false
            dragTimer?.invalidate()
            dragTimer = nil
            return
        }
        if !mouseWasDown {
            // Klik dimulai di dalam notch (mis. nyeret item keluar dari shelf/clipboard) → bukan file masuk.
            dragFromNotch = model.isExpanded && hotRect().contains(NSEvent.mouseLocation)
        }
        mouseWasDown = true
        if fileDragActive { updateRobotLook() } // robot ngelirik file yang lagi diseret
        guard !fileDragActive, !dragFromNotch, dragPasteboard.changeCount != idleDragCount else { return }
        // Papan seret berubah selama tombol ditekan → ada sesuatu yang lagi diseret. File?
        let types = dragPasteboard.types ?? []
        if types.contains(.fileURL) || types.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType")) {
            beginFileDrag()
        } else {
            idleDragCount = dragPasteboard.changeCount // bukan file (mis. teks), abaikan
        }
    }

    private func beginFileDrag() {
        fileDragActive = true
        collapseWork?.cancel()
        collapseWork = nil
        panel.ignoresMouseEvents = false
        model.beginFileDrag()
    }

    private func endFileDrag() {
        fileDragActive = false
        model.endFileDrag()
        // Kasih jeda biar keliatan file-nya masuk, lalu tutup kalau kursor nggak di notch.
        scheduleCollapse(after: 0.9)
    }
}
