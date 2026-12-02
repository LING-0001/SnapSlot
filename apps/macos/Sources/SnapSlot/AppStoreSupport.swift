import AppKit
import WebKit
import UniformTypeIdentifiers
import SnapSlotCore

extension AppDelegate {
    func openPrivacy() {
        let file=uiRoot.appendingPathComponent("privacy/\(locale).html")
        guard FileManager.default.fileExists(atPath:file.path) else{return}
        if let window=privacyWindow,let content=window.contentView as? WKWebView {
            window.title=label("privacy.title","Privacy policy")
            content.loadFileURL(file,allowingReadAccessTo:uiRoot.appendingPathComponent("privacy"))
            window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);return
        }
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:620,height:600),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.title=label("privacy.title","Privacy policy")
        let content=WKWebView(frame:window.contentView!.bounds)
        content.autoresizingMask=[.width,.height]
        content.loadFileURL(file,allowingReadAccessTo:uiRoot.appendingPathComponent("privacy"))
        window.contentView=content;window.center();privacyWindow=window
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }

    #if APP_STORE
    func collectCopiedText() {
        let clipboard=testing ? NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")):.general
        guard let text=clipboard.string(forType:.string),!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            selectionError(label("err.copyTextFirst","Copy some text first, then use the shortcut to collect it."));return
        }
        pinSelection(text)
    }

    // Services delivers the user's explicit selection on its own pasteboard.
    // It never inspects another process or falls back to the general clipboard.
    @objc func collectNote(_ pasteboard:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let text=pasteboard.string(forType:.string),!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,text.utf8.count<=65536 else {
            error.pointee=label("err.copyTextFirst","Copy some text first, then use the shortcut to collect it.") as NSString;return
        }
        pinSelection(text)
    }

    @MainActor func checkAppStore() async throws -> [String] {
        var checks:[String]=[]
        func check(_ condition:Bool,_ message:String) throws {
            guard condition else{throw StoreError.invalidConfiguration(message)}
            checks.append("PASS: "+message)
        }
        let support=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].path
        try check(support.contains("/Containers/app.snapslot.desktop/Data/"),"App Store build runs inside its App Sandbox container")
        let board=NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke"))
        board.clearContents();board.setString("Copied explicitly · 已复制",forType:.string)
        collectCopiedText()
        try check(store.items.last?.text=="Copied explicitly · 已复制","Store shortcut collects explicitly copied Unicode text without Accessibility")
        let services=NSPasteboard(name:NSPasteboard.Name("app.snapslot.services-smoke"))
        services.clearContents();services.setString("Services selection",forType:.string)
        var serviceError:NSString?
        collectNote(services,userData:nil,error:&serviceError)
        try check(serviceError==nil && store.items.last?.text=="Services selection","macOS Services receives the supplied selection")
        let count=store.items.count
        services.clearContents();collectNote(services,userData:nil,error:&serviceError)
        try check(serviceError != nil && store.items.count==count,"Empty Services requests never import old general clipboard text")
        let item=store.items.last!,promise=NoteFilePromise(item:item)
        let destination=testingDataRoot!.appendingPathComponent("promised-note.txt")
        try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
            promise.delegate!.filePromiseProvider(promise,writePromiseTo:destination) { error in
                if let error {continuation.resume(throwing:error)}else{continuation.resume(returning:())}
            }
        }
        let exported=try String(contentsOf:destination,encoding:.utf8)
        try check(exported==item.text && promise.writableTypes(for:board).contains(.string),"File promise writes the exact text payload and also offers plain text")
        openSettings(mode:"preferences")
        for _ in 0..<50 {if let view=settingsWeb,readyViews.contains(ObjectIdentifier(view)){break};try await Task.sleep(nanoseconds:100_000_000)}
        guard let settingsWeb else{throw StoreError.invalidConfiguration("Store settings missing")}
        let settingsOK=try await settingsWeb.evaluateJavaScript("!document.querySelector('[data-update-row]') && !!document.querySelector('[data-shortcut-row=text]')") as? Bool
        try check(settingsOK==true,"Real store WKWebView retains the text shortcut and has no external updater")
        openPrivacy()
        guard let privacy=privacyWindow?.contentView as? WKWebView else{throw StoreError.invalidConfiguration("Offline privacy page missing")}
        for _ in 0..<50 {if !privacy.isLoading, (try? await privacy.evaluateJavaScript("!!document.querySelector('h1')")) as? Bool == true {break};try await Task.sleep(nanoseconds:100_000_000)}
        let privacyOK=try await privacy.evaluateJavaScript("document.querySelectorAll('section').length===5 && location.protocol==='file:'") as? Bool
        try check(privacyOK==true,"Privacy policy opens from the signed bundle without a network connection")
        privacyWindow?.close();closeSettings();services.clearContents()
        return checks
    }
    #endif
}

#if APP_STORE
// A file promise grants the receiving app access to its chosen destination,
// rather than asking it to open a path inside RimNote's private container.
final class NoteFilePromise:NSFilePromiseProvider {
    private let source:URL
    private let text:String?
    private let writer:NoteFileWriter
    init(item:InboxItem) {
        source=item.fileURL;text=item.text
        writer=NoteFileWriter(source:item.fileURL)
        super.init()
        fileType=item.text == nil ? UTType.png.identifier:UTType.utf8PlainText.identifier
        delegate=writer
    }
    override func writableTypes(for pasteboard:NSPasteboard)->[NSPasteboard.PasteboardType] {
        super.writableTypes(for:pasteboard)+[text == nil ? .png:.string]
    }
    override func pasteboardPropertyList(forType type:NSPasteboard.PasteboardType)->Any? {
        if type == .string {return text}
        if type == .png {return try? Data(contentsOf:source)}
        return super.pasteboardPropertyList(forType:type)
    }
}
final class NoteFileWriter:NSObject,NSFilePromiseProviderDelegate {
    private let source:URL
    init(source:URL) {self.source=source}
    func filePromiseProvider(_ filePromiseProvider:NSFilePromiseProvider,fileNameForType fileType:String)->String {source.lastPathComponent}
    func filePromiseProvider(_ filePromiseProvider:NSFilePromiseProvider,writePromiseTo url:URL,completionHandler:@escaping (Error?)->Void) {
        do {try FileManager.default.copyItem(at:source,to:url);completionHandler(nil)}catch{completionHandler(error)}
    }
}
#endif
