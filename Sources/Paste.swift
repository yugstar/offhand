import AppKit

/// Puts text at the cursor of the app in front with Command-V, then gives the clipboard back.
@MainActor func paste(_ text: String) {
    let board = NSPasteboard.general
    let old: [NSPasteboardItem] = (board.pasteboardItems ?? []).map { item in
        let copy = NSPasteboardItem()
        for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
        return copy
    }
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))   // clipboard managers skip it
    board.clearContents()
    board.writeObjects([item])
    let ours = board.changeCount

    let v: CGKeyCode = 9
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: v, keyDown: down)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
    }
    after(0.7) {   // the app in front reads the clipboard a moment later
        guard board.changeCount == ours else { return }   // the user copied something meanwhile
        board.clearContents()
        if !old.isEmpty { board.writeObjects(old) }
    }
}

@MainActor func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(work) }
}
