import AppKit
import ApplicationServices
import PDFKit

@MainActor
final class PDFExpertIntegration {
    struct Context: Equatable {
        let file: URL
        let page: Int?
        let windowID: String
        let windowFrame: CGRect?
        let scrollPositions: [Double]
    }

    struct NoteTarget {
        let context: Context
        let point: CGPoint
    }

    private struct View {
        let context: Context
        let window: AXUIElement
    }

    private static let bundleID = "com.readdle.PDFExpert-Mac"
    private static let pageNoteMenuID = "addNoteAtPointMenuItemAction"
    private static let noteMenuID = "highlightAndAddNoteToSelectedTextMenuItemAction"
    private static let copyMenuID = "copySelectedTextMenuItemAction"
    private var monitor: Any?
    private var lastClick: (point: CGPoint, uptime: TimeInterval)?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            guard event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                  let point = event.cgEvent?.location else { return }
            // AppKit은 이 이벤트 처리기를 메인 스레드에서 호출한다.
            MainActor.assumeIsolated {
                guard let self,
                      NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.bundleID,
                      AXIsProcessTrusted() else { return }
                self.lastClick = (point, event.timestamp)
            }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        lastClick = nil
    }

    func context() -> Context? {
        guard AXIsProcessTrusted(), let app = runningApp else { return nil }
        return view(for: app)?.context
    }

    var isFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.bundleID
    }

    func selectedPages() async throws -> PageSummarySource {
        guard AXIsProcessTrusted() else { throw PageSummaryError.permission }
        guard let app = runningApp, let original = view(for: app)?.context else { throw PageSummaryError.openPage }
        if !isFrontmost { app.activate() }
        guard await poll({ self.isFrontmost ? true : nil }) != nil,
              view(for: app)?.context == original else { throw PageSummaryError.openPage }
        guard let focus = focusedElement(app), ancestor(of: focus, matches: { candidate in
            children(candidate).contains {
                (attribute($0, kAXIdentifierAttribute) as? String)?.hasPrefix("Page (") == true
            }
        }) else { throw PageSummaryError.selectThumbnails }

        let clipboard = NSPasteboard.general
        guard let originalClipboard = clipboardItems(clipboard) else { throw PageSummaryError.copySelection }
        let before = clipboard.changeCount
        // 썸네일 복사는 화면 밖에 있는 선택 페이지도 하나의 PDF로 제공한다.
        try key(8, flags: .maskCommand, app: app)
        guard let copiedChange = await poll(attempts: 100, {
            clipboard.changeCount == before ? nil : clipboard.changeCount
        }) else { throw PageSummaryError.copySelection }

        let pdf = clipboard.data(forType: .pdf)
        if clipboard.changeCount == copiedChange {
            clipboard.clearContents()
            if !originalClipboard.isEmpty { clipboard.writeObjects(originalClipboard) }
        }
        guard let pdf, view(for: app)?.context == original else { throw PageSummaryError.copySelection }
        return try await Task.detached(priority: .userInitiated) {
            try PageSummarySource(file: original.file, windowID: original.windowID, copiedPDF: pdf)
        }.value
    }

    private func focusedElement(_ app: NSRunningApplication) -> AXUIElement? {
        element(attribute(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedUIElementAttribute))
    }

    func savePageNote(_ note: String, source: PageSummarySource) async throws {
        guard AXIsProcessTrusted() else { throw PageSummaryError.permission }
        guard let app = runningApp else { throw PageSummaryError.bringPageIntoView }
        func matchesDocument(_ view: View) -> Bool {
            view.context.file == source.file && view.context.windowID == source.windowID
        }
        guard let original = view(for: app), matchesDocument(original) else {
            throw PageSummaryError.bringPageIntoView
        }
        guard await source.firstPageStillMatches() else { throw PageSummaryError.selectionChanged }
        let page = source.firstPage.number
        if await isSaved(note, file: source.file, page: page) { return }

        app.activate()
        AXUIElementPerformAction(original.window, kAXRaiseAction as CFString)
        guard await poll({ self.isFrontmost ? true : nil }) != nil,
              var current = view(for: app), matchesDocument(current) else { throw PageSummaryError.bringPageIntoView }
        if current.context.page != page {
            try await goToPage(source.firstPage, window: current.window, app: app)
            guard let moved = await poll({ () -> View? in
                guard let next = self.view(for: app), matchesDocument(next), next.context.page == page else {
                    return nil
                }
                return next
            }) else { throw PageSummaryError.bringPageIntoView }
            current = moved
        }
        guard let points = await poll({ () -> [CGPoint]? in
            let points = self.pageAnchors(in: current.window, app: app)
            return points.isEmpty ? nil : points
        }), view(for: app)?.context == current.context,
            noteEditor(in: current.window) == nil else { throw PageSummaryError.bringPageIntoView }

        for point in points {
            guard view(for: app)?.context == current.context else { throw PageSummaryError.bringPageIntoView }
            try rightClick(point, app: app)
            if let menu = await poll({ self.contextMenu(in: current.window) }) {
                if let item = find(in: menu, id: Self.pageNoteMenuID),
                   view(window: current.window)?.context == current.context {
                    try clickMenuItem(item, app: app)
                    try await fillAndConfirmNote(note, file: source.file, page: page, window: current.window, app: app)
                    return
                }
                AXUIElementPerformAction(menu, "AXCancel" as CFString)
                if contextMenu(in: current.window) != nil { try key(53, app: app) }
                guard await poll({ self.contextMenu(in: current.window) == nil ? true : nil }) != nil else {
                    throw PageSummaryError.bringPageIntoView
                }
            }
        }
        throw PageSummaryError.bringPageIntoView
    }

    private func pageAnchors(in window: AXUIElement, app: NSRunningApplication) -> [CGPoint] {
        guard let document = tree(window, maxDepth: 5).first(where: {
            (attribute($0, kAXIdentifierAttribute) as? String)?.hasPrefix("PDFDocumentView ") == true
        }), let scroll = documentScroll(document), let viewport = frame(scroll), !viewport.isEmpty else { return [] }

        let center = CGPoint(x: viewport.midX, y: viewport.midY)
        let pages = children(scroll).compactMap { item -> CGRect? in
            guard attribute(item, kAXIdentifierAttribute) as? String == "pageImageView" else { return nil }
            return frame(item)
        }
        let candidates = pages.filter { $0.contains(center) }
        guard candidates.count == 1, let page = candidates.first else { return [] }
        // 두 페이지를 좌우로 표시하면 현재 페이지의 좌표를 확정하기 어렵다.
        guard !pages.contains(where: {
            let overlap = $0.intersection(viewport)
            return !$0.intersects(page) && !overlap.isEmpty && overlap.height > viewport.height / 2
        }) else { return [] }
        let visible = page.intersection(viewport)
        guard visible.width > 170, visible.height > 140 else { return [] }
        return [80.0, 175, 260].compactMap { offset in
            guard offset < visible.width - 30 else { return nil }
            let point = CGPoint(x: visible.maxX - offset, y: visible.minY + 72)
            guard let hit = visibleElement(at: point, app: app),
                  ancestor(of: hit, matches: {
                      (attribute($0, kAXIdentifierAttribute) as? String)?.hasPrefix("PDFDocumentView ") == true
                  }) else { return nil }
            return point
        }
    }

    private func contextMenu(in window: AXUIElement) -> AXUIElement? {
        tree(window, maxDepth: 7).first { attribute($0, kAXRoleAttribute) as? String == kAXMenuRole }
    }

    private func visibleElement(at point: CGPoint, app: NSRunningApplication) -> AXUIElement? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
              let hit else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(hit, &pid) == .success, pid == app.processIdentifier else { return nil }
        return hit
    }

    private func goToPage(_ page: PageSummarySource.Page, window: AXUIElement, app: NSRunningApplication) async throws {
        if let indicator = find(in: window, id: "page-number-indicator-total-pages"),
           let bounds = frame(indicator), !bounds.isEmpty {
            let point = CGPoint(x: bounds.midX, y: bounds.midY)
            if visibleElement(at: point, app: app) != nil {
                try click(point, button: .left, events: [.leftMouseDown, .leftMouseUp], app: app)
            } else {
                try key(5, flags: [.maskAlternate, .maskCommand], app: app)
            }
        } else {
            try key(5, flags: [.maskAlternate, .maskCommand], app: app)
        }

        let application = AXUIElementCreateApplication(app.processIdentifier)
        guard let sheet = await poll({ () -> AXUIElement? in
            guard let candidate = self.element(self.attribute(application, kAXFocusedWindowAttribute)),
                  self.attribute(candidate, kAXRoleAttribute) as? String == kAXSheetRole else { return nil }
            return candidate
        }), let field = children(sheet).first(where: {
            attribute($0, kAXRoleAttribute) as? String == kAXTextFieldRole
        }), let go = element(attribute(sheet, kAXDefaultButtonAttribute))
        else { throw PageSummaryError.bringPageIntoView }
        let number = String(page.number)
        guard AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, number as CFString) == .success,
              let value = attribute(field, kAXValueAttribute) as? String,
              value == number || value == page.label else {
            try? key(53, app: app)
            throw PageSummaryError.bringPageIntoView
        }
        if let bounds = frame(go), !bounds.isEmpty,
           visibleElement(at: CGPoint(x: bounds.midX, y: bounds.midY), app: app) != nil {
            try clickMenuItem(go, app: app)
        } else {
            try key(36, app: app)
        }
    }

    private func ancestor(of element: AXUIElement, matches: (AXUIElement) -> Bool) -> Bool {
        var next: AXUIElement? = element
        for _ in 0..<8 {
            guard let current = next else { return false }
            if matches(current) { return true }
            next = self.element(attribute(current, kAXParentAttribute))
        }
        return false
    }

    func takeNoteTarget(for context: Context?) -> NoteTarget? {
        defer { lastClick = nil }
        guard let lastClick, let context, context.windowFrame?.contains(lastClick.point) == true,
              ProcessInfo.processInfo.systemUptime - lastClick.uptime < 45 else { return nil }
        return NoteTarget(context: context, point: lastClick.point)
    }

    func saveNote(_ note: String, selection: String, page: Int, target: NoteTarget) async throws {
        guard AXIsProcessTrusted() else { throw NoteError.permission }
        guard let app = runningApp, view(for: app)?.context == target.context else { throw NoteError.changed }
        if await isSaved(note, file: target.context.file, page: page) { return }

        app.activate()
        guard await poll({ NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier ? true : nil }) != nil,
              let current = view(for: app), current.context == target.context else { throw NoteError.changed }
        guard noteEditor(in: current.window) == nil else { throw NoteError.editor }

        let clipboard = NSPasteboard.general
        guard let originalClipboard = clipboardItems(clipboard) else { throw NoteError.clipboard }
        try rightClick(target.point, app: app)
        guard let copy = await poll({ self.find(in: current.window, id: Self.copyMenuID) }),
              find(in: current.window, id: Self.noteMenuID) != nil else {
            try? key(53, app: app)
            throw NoteError.changed
        }
        guard view(window: current.window)?.context == target.context else {
            try? key(53, app: app)
            throw NoteError.changed
        }

        let initialCount = clipboard.changeCount
        try clickMenuItem(copy, app: app)
        guard let copied = await poll({ () -> (text: String, count: Int)? in
            guard clipboard.changeCount != initialCount, let text = clipboard.string(forType: .string) else {
                return nil
            }
            return (text, clipboard.changeCount)
        }) else { throw NoteError.clipboard }
        if clipboard.changeCount == copied.count {
            clipboard.clearContents()
            if !originalClipboard.isEmpty { clipboard.writeObjects(originalClipboard) }
        }
        guard Self.normalizedSelection(copied.text) == Self.normalizedSelection(selection),
              await poll({ self.find(in: current.window, id: Self.copyMenuID) == nil ? true : nil }) != nil,
              view(for: app)?.context == target.context
        else { throw NoteError.changed }

        try rightClick(target.point, app: app)
        guard let noteCommand = await poll({ self.find(in: current.window, id: Self.noteMenuID) }),
              view(window: current.window)?.context == target.context else {
            try? key(53, app: app)
            throw NoteError.changed
        }
        try clickMenuItem(noteCommand, app: app)
        try await fillAndConfirmNote(note, file: target.context.file, page: page, window: current.window, app: app)
    }

    private func fillAndConfirmNote(_ note: String, file: URL, page: Int, window: AXUIElement,
                                    app: NSRunningApplication) async throws {
        guard let editor = await poll({ self.noteEditor(in: window) }),
              AXUIElementSetAttributeValue(editor, kAXValueAttribute as CFString, note as CFString) == .success,
              attribute(editor, kAXValueAttribute) as? String == note else {
            throw NoteError.editor
        }
        try key(53, app: app)
        guard await poll({ self.noteEditor(in: window) == nil ? true : nil }) != nil else { throw NoteError.editor }
        try key(1, flags: .maskCommand, app: app)

        for _ in 0..<12 {
            if await isSaved(note, file: file, page: page) { return }
            try await Task.sleep(for: .milliseconds(160))
        }
        throw NoteError.unconfirmed
    }

    private var runningApp: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first
    }

    private func view(for app: NSRunningApplication) -> View? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = element(attribute(appElement, kAXFocusedWindowAttribute))
            ?? element(attribute(appElement, kAXMainWindowAttribute)) else { return nil }
        return view(window: window)
    }

    private func view(window: AXUIElement) -> View? {
        guard let windowID = attribute(window, kAXIdentifierAttribute) as? String else { return nil }
        var file: URL?
        var page: Int?
        var scrollPositions: [Double] = []
        let prefix = "PDFDocumentView "
        for child in tree(window, maxDepth: 6) {
            let identifier = attribute(child, kAXIdentifierAttribute) as? String ?? ""
            if identifier.hasPrefix(prefix) {
                let path = String(identifier.dropFirst(prefix.count))
                if path.hasPrefix("/") {
                    file = URL(fileURLWithPath: path).standardizedFileURL
                }
                if let scroll = documentScroll(child) {
                    scrollPositions = children(scroll).compactMap {
                        guard attribute($0, kAXRoleAttribute) as? String == kAXScrollBarRole else { return nil }
                        return (attribute($0, kAXValueAttribute) as? NSNumber)?.doubleValue
                    }
                }
            }
            if identifier == "page-number-indicator-total-pages",
               let value = attribute(child, kAXValueAttribute) as? String,
               let number = value.split(whereSeparator: { !$0.isNumber }).first {
                page = Int(number)
            }
            if file != nil, page != nil { break }
        }
        guard let file else { return nil }
        return View(context: Context(file: file, page: page, windowID: windowID, windowFrame: frame(window),
                                     scrollPositions: scrollPositions), window: window)
    }

    private func documentScroll(_ document: AXUIElement) -> AXUIElement? {
        children(document).first { attribute($0, kAXRoleAttribute) as? String == kAXScrollAreaRole }
    }

    private func noteEditor(in window: AXUIElement) -> AXUIElement? {
        guard let editor = find(in: window, id: "contents"),
              attribute(editor, kAXRoleAttribute) as? String == kAXTextAreaRole else { return nil }
        return editor
    }

    private func isSaved(_ note: String, file: URL, page: Int) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            guard let document = PDFDocument(url: file), page >= 1,
                  let pdfPage = document.page(at: page - 1) else { return false }
            return pdfPage.annotations.contains { $0.contents == note }
        }.value
    }

    private func rightClick(_ point: CGPoint, app: NSRunningApplication) throws {
        try click(point, button: .right, events: [.rightMouseDown, .rightMouseUp], app: app)
    }

    private func clickMenuItem(_ item: AXUIElement, app: NSRunningApplication) throws {
        guard let bounds = frame(item), !bounds.isEmpty else { throw NoteError.changed }
        let point = CGPoint(x: bounds.midX, y: bounds.midY)
        try click(point, button: .left, events: [.leftMouseDown, .leftMouseUp], app: app)
    }

    private func click(_ point: CGPoint, button: CGMouseButton, events: [CGEventType],
                       app: NSRunningApplication) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw NoteError.changed
        }
        for type in events {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                                      mouseButton: button) else { throw NoteError.permission }
            event.post(tap: .cghidEventTap)
        }
    }

    private func key(_ code: CGKeyCode, flags: CGEventFlags = [], app: NSRunningApplication) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw NoteError.changed
        }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else {
                throw NoteError.permission
            }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
    }

    private func poll<T>(attempts: Int = 25, _ read: () -> T?) async -> T? {
        for _ in 0..<attempts {
            if let result = read() { return result }
            if Task.isCancelled { return nil }
            try? await Task.sleep(for: .milliseconds(45))
        }
        return nil
    }

    private func clipboardItems(_ clipboard: NSPasteboard) -> [NSPasteboardItem]? {
        var contents: [NSPasteboardItem] = []
        for item in clipboard.pasteboardItems ?? [] {
            let snapshot = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), snapshot.setData(data, forType: type) else { return nil }
            }
            contents.append(snapshot)
        }
        return contents
    }

    private func find(in root: AXUIElement, id: String) -> AXUIElement? {
        tree(root, maxDepth: 8).first { attribute($0, kAXIdentifierAttribute) as? String == id }
    }

    private func tree(_ root: AXUIElement, maxDepth: Int) -> AnySequence<AXUIElement> {
        AnySequence {
            var pending = [(root, 0)]
            return AnyIterator<AXUIElement> {
                guard let (item, depth) = pending.popLast() else { return nil }
                if depth < maxDepth {
                    pending.append(contentsOf: self.children(item).reversed().map { ($0, depth + 1) })
                }
                return item
            }
        }
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private func frame(_ window: AXUIElement) -> CGRect? {
        guard let position = attribute(window, kAXPositionAttribute),
              let size = attribute(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &point),
              AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &dimensions) else { return nil }
        return CGRect(origin: point, size: dimensions)
    }

    private static func normalizedSelection(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping.filter { !$0.isWhitespace }
    }

    enum NoteError: LocalizedError {
        case permission, changed, clipboard, editor, unconfirmed, targetMissing

        var errorDescription: String? {
            switch self {
            case .permission: "자동 저장에 손쉬운 사용 권한이 필요해요. PDF Expert 연동 설정에서 앱을 허용해 주세요."
            case .changed: "원래 선택한 문장이나 PDF 위치를 확인할 수 없어요. PDF Expert에서 같은 문장을 다시 선택하거나 메모를 복사해 붙여넣어 주세요."
            case .clipboard: "PDF Expert가 복사한 문장을 확인할 수 없어요. 메모를 복사해 PDF Expert의 Note에 붙여넣을 수 있어요."
            case .editor: "PDF Expert의 Note 입력란을 확인할 수 없어요. PDF Expert에서 열린 Note를 확인해 주세요."
            case .unconfirmed: "PDF Expert에 메모를 입력했지만 파일 저장을 확인하지 못했어요. PDF Expert에서 Note를 확인해 주세요."
            case .targetMissing: "자동 저장은 질문 앱을 실행한 뒤 PDF Expert에서 문장을 우클릭해 시작해 주세요. 지금 답변은 메모를 복사해 붙여넣을 수 있어요."
            }
        }
    }
}
