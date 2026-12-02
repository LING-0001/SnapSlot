import AppKit
import WebKit
import Carbon
import ApplicationServices
import ImageIO
import ServiceManagement
import UniformTypeIdentifiers
import SnapSlotCore

final class NotePanel: NSPanel {
    var keyboardAccess = false
    override var canBecomeKey: Bool { keyboardAccess }
    override var canBecomeMain: Bool { false }
}
final class SettingsSurface: NSVisualEffectView {
    var onDragBegan: (() -> Void)?
    var onDragEnded: ((NSPoint,NSPoint) -> Void)?
    private var dragAnchor:NSPoint?
    private var dragOrigin:NSPoint?
    override func hitTest(_ point:NSPoint) -> NSView? {
        let local=convert(point,from:superview),top=bounds.maxY-local.y
        guard bounds.contains(local) else{return nil}
        let lights=top>=6 && top<=30 && local.x>=6 && local.x<=70
        if (top<40 && !lights) || (top>=40 && (local.x<12 || local.x>bounds.width-12 || local.y<14)) {return self}
        return super.hitTest(point)
    }
    override func mouseDown(with event:NSEvent) {
        guard let window else{return}
        onDragBegan?();dragAnchor=event.locationInWindow;dragOrigin=window.frame.origin
    }
    override func mouseDragged(with event:NSEvent) {
        guard let window,let dragAnchor else{return}
        let pointer=window.convertPoint(toScreen:event.locationInWindow)
        var origin=NSPoint(x:pointer.x-dragAnchor.x,y:pointer.y-dragAnchor.y)
        if let screen=NSScreen.screens.first(where:{$0.frame.contains(pointer)}) ?? window.screen {
            let work=screen.visibleFrame
            origin.x=min(max(origin.x,work.minX-window.frame.width+80),work.maxX-80)
            origin.y=min(max(origin.y,work.minY-window.frame.height+40),work.maxY-window.frame.height)
        }
        window.setFrameOrigin(origin)
    }
    override func mouseUp(with event:NSEvent) {
        if let before=dragOrigin,let window {onDragEnded?(before,window.frame.origin)}
        dragAnchor=nil;dragOrigin=nil
    }
}
// A single alpha mask lets AppKit tint the symbol and pin together for the menu bar,
// independently of the app's window appearance or the colour of the wallpaper.
func menuBarSymbol(size:NSSize,pinned:Bool) -> NSImage {
    let image=NSImage(size:size,flipped:true){_ in
        NSColor.black.setFill();NSColor.black.setStroke()
        NSGraphicsContext.saveGraphicsState()
        let transform=NSAffineTransform()
        transform.translateX(by:(size.width-17)/2,yBy:(size.height-15)/2)
        transform.scaleX(by:17/18,yBy:15/16);transform.concat()
        NSBezierPath(roundedRect:NSRect(x:1,y:1.2,width:16,height:1.4),xRadius:0.7,yRadius:0.7).fill()
        let body=NSBezierPath(roundedRect:NSRect(x:4,y:4,width:10,height:8.5),xRadius:2,yRadius:2)
        body.lineWidth=1.5;body.stroke()
        NSBezierPath(ovalIn:NSRect(x:7.4,y:2.4,width:3.2,height:3.2)).fill()
        NSGraphicsContext.restoreGraphicsState()
        if pinned {NSBezierPath(ovalIn:NSRect(x:size.width-4,y:size.height-3,width:3,height:3)).fill()}
        return true
    }
    image.isTemplate=true
    return image
}
final class NativeWebView: WKWebView, NSDraggingSource {
    var onDragEnded: ((NSDragOperation) -> Void)?
    var onPointerMoved: ((NSPoint?) -> Void)?
    private var hoverTracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking {removeTrackingArea(hoverTracking)}
        guard onPointerMoved != nil else{hoverTracking=nil;return}
        let area=NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited],owner:self,userInfo:nil)
        addTrackingArea(area);hoverTracking=area
    }
    override func mouseMoved(with event:NSEvent) {super.mouseMoved(with:event);onPointerMoved?(convert(event.locationInWindow,from:nil))}
    override func mouseEntered(with event:NSEvent) {super.mouseEntered(with:event);onPointerMoved?(convert(event.locationInWindow,from:nil))}
    override func mouseExited(with event:NSEvent) {super.mouseExited(with:event);onPointerMoved?(nil)}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) { onDragEnded?(operation) }
}
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    struct FloatSession {
        let id: String
        let panel: NotePanel
        let web: NativeWebView
        let material: NSVisualEffectView
        var opacity: Double
        var mouseDown: NSEvent?
    }
    let testing = CommandLine.arguments.contains("--smoke-test") || CommandLine.arguments.contains("--dock-menu-check") || CommandLine.arguments.contains("--status-icon-check")
    var previewing=false
    var composing=false
    var uiRoot: URL!
    var store: SessionStore!
    var panel: NotePanel!
    var web: NativeWebView!
    var dropView: DropTargetView!
    var dropArmed = false
    var dropHovering = false
    var lastDragCount = NSPasteboard(name: .drag).changeCount
    var privacyWindow: NSWindow?
    var settings: NSWindow?
    var settingsWeb: NativeWebView?
    var trayPanel: NotePanel?
    var trayWeb: NativeWebView?
    var floats: [String: FloatSession] = [:]
    var materialViews: [String:NSVisualEffectView] = [:]
    var cardHitAreas: [(center:NSPoint,size:NSSize,angle:Double)] = []
    var arming = false
    var appearance = "glass"
    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.5" }
    var allViews: [NativeWebView] { [web,settingsWeb,trayWeb].compactMap{$0} }
    var status: NSStatusItem?
    var statusSymbolPinned:Bool?
    var hotkeys: HotKeys?
    var shortcutChanges: [ShortcutChange] = []
    var recordingShortcut = false
    let shortcutRecording = ShortcutRecording()
    var settingsMouseDown: NSEvent?
    var preferences: PreferencesStore!
    var settingsMode = ""
    var collectingText = false
    var clipboardIntake: ClipboardIntake?
    var lastPointerUpdate = 0.0
    var pointerInside = false
    var globalMonitor: Any?
    var localMonitor: Any?
    var menuCopy: [String:[String:String]] = [:]
    var hover: Timer?
    var dismiss: Timer?
    var hideWork: DispatchWorkItem?
    var lastMouse: NSEvent?
    var activeScreen: NSScreen { currentScreen ?? NSScreen.main ?? NSScreen.screens[0] }
    var currentScreen: NSScreen?
    var expanded = false, pinned = false, dragging = false
    var previousEdge = false
    var peekUntil = Date.distantPast
    var locale = "en"
    var readyViews = Set<ObjectIdentifier>()
    var sentItems: [ObjectIdentifier:Set<String>] = [:]
    var lastError: String?
    var previews: [URL:String] = [:]
    var testingDataRoot: URL?
    var smokeStarted = false
    var previousApplication: NSRunningApplication?
    var restoredHandoff: URL?
    var startupFailed = false
    let names = ["English","简体中文","繁體中文","日本語","한국어","Español"]
    let locales = ["en","zh-Hans","zh-Hant","ja","ko","es"]
    func label(_ en: String, _ zh: String) -> String { menuCopy[locale]?[en] ?? (locale.hasPrefix("zh") ? zh : en) }
    func localizedError(_ error: Error) -> String {
        if let storeError = error as? StoreError, let key = storeError.errorKey, let text = menuCopy[locale]?[key] { return text }
        if let prefError = error as? PreferencesError, let text = menuCopy[locale]?[prefError.errorKey] { return text }
        let ns = error as NSError
        if let text = menuCopy[locale]?[ns.localizedDescription] { return text }
        return error.localizedDescription
    }
    func argument(_ key: String) -> String? { guard let index = CommandLine.arguments.firstIndex(of:key), index+1 < CommandLine.arguments.count else { return nil };return CommandLine.arguments[index+1] }
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            NSApp.setActivationPolicy(testing ? .accessory : .regular)
            if !testing, let identifier = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier:identifier).filter({$0.processIdentifier != ProcessInfo.processInfo.processIdentifier}).count > 0 { NSApp.terminate(nil);return }
            if let image=brandIcon() {NSApp.applicationIconImage=image}
            uiRoot = argument("--ui-root").map { URL(fileURLWithPath:$0,isDirectory:true) } ?? Bundle.main.resourceURL!.appendingPathComponent("NativeUI",isDirectory:true)
            uiRoot = uiRoot.absoluteURL.standardizedFileURL
            guard uiRoot.isFileURL,FileManager.default.fileExists(atPath:uiRoot.appendingPathComponent("index.html").path) else{throw StoreError.invalidConfiguration("Offline UI files are missing")}
            menuCopy = (try? JSONSerialization.jsonObject(with:Data(contentsOf:uiRoot.appendingPathComponent("menus.json")))) as? [String:[String:String]] ?? [:]
            let appData = testing ? FileManager.default.temporaryDirectory.appendingPathComponent("SnapSlot-Smoke-"+UUID().uuidString) : FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("SnapSlot",isDirectory:true)
            if testing {testingDataRoot=appData}
            store = try SessionStore(root:appData.appendingPathComponent("Sessions",isDirectory:true))
            preferences=PreferencesStore(url:appData.appendingPathComponent("preferences.json"),legacyCollection:testing || UserDefaults.standard.object(forKey:"collectImages") as? Bool != false)
            if !testing {
                NSApp.setActivationPolicy(preferences.value.showInDock ? .regular : .accessory)
                #if !APP_STORE
                try restoreUpdateHandoff(appData:appData)
                #endif
            }
            let preferred = UserDefaults.standard.string(forKey:"locale") ?? Locale.preferredLanguages.first ?? "en"
            locale = preferred.hasPrefix("zh") ? (preferred.contains("Hant") || preferred.contains("TW") || preferred.contains("HK") ? "zh-Hant":"zh-Hans") : locales.first(where:{preferred.hasPrefix($0)}) ?? "en"
            appearance = testing ? "glass" : UserDefaults.standard.string(forKey:"websiteAppearance") ?? "glass"
            if !["glass","paper","graphite"].contains(appearance) {appearance="glass"}
            panel = NotePanel(contentRect:.init(x:0,y:0,width:900,height:180),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.isFloatingPanel=true;panel.hidesOnDeactivate=false;panel.becomesKeyOnlyIfNeeded=true
            panel.acceptsMouseMovedEvents=true
            panel.backgroundColor = .clear;panel.isOpaque=false;panel.hasShadow=false;panel.appearance=NSAppearance(named:.aqua)
            panel.level = .statusBar;panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
            panel.isReleasedWhenClosed=false;panel.title="RimNote";panel.delegate=self
            let surface=NSView(frame:panel.contentView!.bounds);surface.autoresizingMask=[.width,.height]
            web=makeWebView(mode:"rail");web.frame=surface.bounds;web.autoresizingMask=[.width,.height];surface.addSubview(web)
            dropView=DropTargetView(frame:surface.bounds);dropView.autoresizingMask=[.width,.height]
            dropView.onDragHoverChanged={ [weak self] active in self?.handleDropHover(active) }
            dropView.onDropped={ [weak self] payloads in self?.handleDroppedPayloads(payloads) }
            surface.addSubview(dropView)
            panel.contentView=surface
            // Create the menu-bar entry independently of clipboard intake and
            // WebKit readiness. A failed secondary feature must not remove it.
            setupMenu()
            #if APP_STORE
            NSApp.servicesProvider=self
            #endif
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in self?.writeStartupDiagnostics() }
            if testing {DispatchQueue.main.asyncAfter(deadline:.now()+15){if !self.smokeStarted {self.fatal(StoreError.invalidConfiguration("Offline interface did not initialize"))}}}
            if testing { seed();reveal(focus:false) } else {
                configureClipboardIntake();startPointerObservation();hotkeys=HotKeys()
                do {
                    let result=try hotkeys!.resolve(preferences.value)
                    if result.preferences != preferences.value {try preferences.save(result.preferences)}
                    shortcutChanges=result.changes
                    if !shortcutChanges.isEmpty {DispatchQueue.main.async{self.openSettings(mode:"preferences")}}
                } catch {self.error(error);DispatchQueue.main.async{self.openSettings(mode:"preferences")}}
                hotkeys?.action={ [weak self] id in guard let self else{return};if id==3 {self.collectSelectedText()}else { self.toggleRailFromShortcut() } }
            }
            NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(willSleep),name:NSWorkspace.willSleepNotification,object:nil)
            NotificationCenter.default.addObserver(self,selector:#selector(screenChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        } catch { fatal(error) }
    }
    func makeWebView(mode:String) -> NativeWebView {
        let configuration=WKWebViewConfiguration()
        configuration.userContentController.add(self,name:"snapslot")
        if testing {configuration.userContentController.addUserScript(WKUserScript(source:"addEventListener('error',e=>webkit.messageHandlers.snapslot.postMessage({type:'uiError',message:e.message}));addEventListener('unhandledrejection',e=>webkit.messageHandlers.snapslot.postMessage({type:'uiError',message:String(e.reason)}));",injectionTime:.atDocumentStart,forMainFrameOnly:true))}
        let view=NativeWebView(frame:.zero,configuration:configuration)
        view.navigationDelegate=self;view.uiDelegate=self
        view.setValue(false,forKey:"drawsBackground");view.underPageBackgroundColor = .clear
        view.onDragEnded={ [weak self] operation in guard let self else{return};self.dragging=false;self.scheduleDismiss() }
        if mode=="tray" {
            view.onPointerMoved={ [weak self,weak view] point in
                guard let self,let view else{return}
                self.send(["type":"pointer","x":point.map{$0.x as Any} ?? NSNull(),"y":point.map{(view.isFlipped ? $0.y:view.bounds.height-$0.y) as Any} ?? NSNull()],to:view)
            }
        }
        var components=URLComponents(url:uiRoot.appendingPathComponent("index.html"),resolvingAgainstBaseURL:true)!
        if mode != "rail" { components.queryItems=[URLQueryItem(name:"mode",value:mode)] }
        view.loadFileURL(components.url!,allowingReadAccessTo:uiRoot)
        return view
    }
    func send(_ message:[String:Any],to view:WKWebView) {
        guard readyViews.contains(ObjectIdentifier(view)) else { return }
        view.callAsyncJavaScript("window.snapslotReceive(message)",arguments:["message":message],in:nil,in:.page) { _ in }
    }
    func screenAtPointer() -> NSScreen? {
        let point=NSEvent.mouseLocation
        return NSScreen.screens.first {point.x >= $0.frame.minX && point.x < $0.frame.maxX && point.y >= $0.frame.minY && point.y <= $0.frame.maxY}
    }
    func chooseScreenIfHidden() {if !expanded {currentScreen=screenAtPointer() ?? NSScreen.main}}
    func displayID(_ screen:NSScreen) -> String { String(describing:screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] ?? "main") }
    func imagePNG(_ image:NSImage) throws -> Data {
        guard let tiff=image.tiffRepresentation,let bitmap=NSBitmapImageRep(data:tiff),let data=bitmap.representation(using:.png,properties:[:]) else { throw StoreError.invalidImage };return data
    }
    func preview(_ url:URL) -> String {
        if let cached=previews[url] {return cached}
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),let cgImage=CGImageSourceCreateImageAtIndex(source,0,nil) else { return "" }
        let value=ClipboardIntake.encodeThumbnailDataURI(from:cgImage)
        previews[url]=value;return value
    }
    func loadFullPreview(for item:InboxItem,into view:WKWebView) {
        guard item.kind=="image" else{return}
        let url=item.fileURL,id=item.id
        DispatchQueue.global(qos:.userInitiated).async { [weak self,weak view] in
            guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),
                  let cgImage=CGImageSourceCreateImageAtIndex(source,0,nil) else{return}
            let src:String
            if max(cgImage.width,cgImage.height)<=2560,let raw=try? Data(contentsOf:url),raw.count<=6*1024*1024 {
                src="data:image/png;base64,"+raw.base64EncodedString()
            } else {
                src=ClipboardIntake.encodeThumbnailDataURI(from:cgImage,maxEdge:2560)
            }
            guard !src.isEmpty else{return}
            DispatchQueue.main.async {
                guard let self,let view,self.readyViews.contains(ObjectIdentifier(view)) else{return}
                self.send(["type":"previewImage","id":id,"src":src],to:view)
            }
        }
    }
    func state(focus:Bool=false) {
        updateStatusIndicator()
        for view in allViews where readyViews.contains(ObjectIdentifier(view)) {
            let key=ObjectIdentifier(view),known=sentItems[key] ?? []
            let visible=view===web ? store.items:[]
            let data:[[String:Any]]=visible.map { item in
                var value:[String:Any]=["id":item.id,"kind":item.kind,"title":item.title]
                if let w=item.width {value["width"]=w}
                if let h=item.height {value["height"]=h}
                if !known.contains(item.id) {
                    if let text=item.text {value["text"]=text} else {value["preview"]=preview(item.fileURL)}
                }
                return value
            }
            let message:[String:Any]=["type":"state","items":data,"locale":locale,"expanded":expanded,"reducedMotion":NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,"focus":focus,"pinned":pinned,"arming":arming,"appearance":appearance,"count":store.items.count,"platform":"macos","version":currentVersion]
            send(message,to:view)
            sentItems[key]=Set(visible.map{$0.id})
        }
        syncFloats()
    }
    func error(_ error:Error) {
        let message=localizedError(error)
        lastError=message
        for view in allViews { send(["type":"error","message":message],to:view) }
    }
    func sizePanel() {
        // Side cards rotate below the 230 px dial; leave room for their shadows.
        let screen=activeScreen,height=previewing ? min(CGFloat(720),activeScreen.visibleFrame.height):CGFloat(360)
        panel.setFrame(NSRect(x:screen.frame.minX,y:screen.visibleFrame.maxY-height,width:screen.frame.width,height:height),display:true)
    }
    func toggleRailFromShortcut() {
        let target=screenAtPointer() ?? NSScreen.main ?? activeScreen
        if expanded && displayID(target)==displayID(activeScreen) {
            collapse()
        } else {
            currentScreen=target
            reveal(focus:true)
        }
    }
    func reveal(focus:Bool,peek:Bool=false) {
        hover?.invalidate();dismiss?.invalidate();hideWork?.cancel();arming=false
        if !expanded && !peek { currentScreen=screenAtPointer() ?? NSScreen.main }
        expanded=true;panel.keyboardAccess=focus;panel.ignoresMouseEvents=false
        if peek { peekUntil=Date().addingTimeInterval(4) }
        sizePanel();panel.orderFrontRegardless();state(focus:focus)
        if focus { previousApplication=NSWorkspace.shared.frontmostApplication;NSApp.activate(ignoringOtherApps:true);panel.makeKey();panel.makeFirstResponder(web) }
        if peek { scheduleDismiss() }
        if !testing {setupMenu()}
    }
    func collapse() {
        hover?.invalidate();dismiss?.invalidate();hideWork?.cancel();expanded=false;pinned=false;arming=false;previewing=false;composing=false;panel.keyboardAccess=false
        disarmDropTarget()
        closeTray()
        panel.ignoresMouseEvents=true;pointerInside=false;send(["type":"pointer","x":NSNull(),"y":NSNull()],to:web);state()
        if !testing {setupMenu()}
        let work=DispatchWorkItem{ [weak self] in guard let self,!self.expanded,!self.arming,!self.dropArmed else{return};self.panel.orderOut(nil);self.materialViews.values.forEach{$0.removeFromSuperview()};self.materialViews.removeAll() }
        hideWork=work;DispatchQueue.main.asyncAfter(deadline:.now()+(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0:0.24),execute:work)
    }
    func scheduleDismiss() {
        dismiss?.invalidate()
        guard expanded,!pinned,!dragging,!previewing,!composing,!dropHovering,trayPanel==nil else{return}
        let delay=max(0.45,peekUntil.timeIntervalSinceNow)
        dismiss=Timer.scheduledTimer(withTimeInterval:delay,repeats:false){ [weak self] _ in guard let self else{return};if !self.keepOpenAtPointer() { self.collapse() } }
    }
    var dismissalPointer: () -> NSPoint = { NSEvent.mouseLocation }
    var dismissalButtons: () -> Int = { NSEvent.pressedMouseButtons }
    func keepOpenAtPointer() -> Bool {
        if previewing || composing || dropHovering || dismissalButtons() != 0 {return true}
        let point=dismissalPointer(),screen=activeScreen
        let local=web.convert(panel.convertPoint(fromScreen:point),from:nil)
        let y=web.isFlipped ? local.y:web.bounds.height-local.y
        if cardHitAreas.contains(where:{area in let dx=local.x-area.center.x,dy=y-area.center.y;return abs(dx*cos(area.angle)+dy*sin(area.angle))<=area.size.width/2+12 && abs(-dx*sin(area.angle)+dy*cos(area.angle))<=area.size.height/2+12}) {return true}
        return point.x>=screen.frame.minX && point.x<=screen.frame.maxX && point.y>=screen.visibleFrame.maxY-230 && point.y<=screen.frame.maxY
    }
    func canReveal(on screen:NSScreen) -> Bool {
        guard NSEvent.pressedMouseButtons==0,!dragging else{return false}
        guard let front=NSWorkspace.shared.frontmostApplication,front.processIdentifier != ProcessInfo.processInfo.processIdentifier,let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else{return true}
        let primaryTop=NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        for window in windows where (window[kCGWindowOwnerPID as String] as? Int)==Int(front.processIdentifier) && (window[kCGWindowLayer as String] as? Int)==0 {
            guard let rect=window[kCGWindowBounds as String] as? [String:CGFloat] else{continue}
            if (rect["X"] ?? .infinity)<=screen.frame.minX+1 && (rect["Y"] ?? .infinity)<=primaryTop-screen.frame.maxY+1 && (rect["Width"] ?? 0)>=screen.frame.width-1 && (rect["Height"] ?? 0)>=screen.frame.height-1 { return false }
        };return true
    }
    func armDropTarget(on screen:NSScreen) {
        guard !dropArmed else{return}
        dropArmed=true;currentScreen=screen;hideWork?.cancel();sizePanel()
        dropView.isHidden=false;panel.ignoresMouseEvents=false;panel.orderFrontRegardless()
        send(["type":"dropTarget","active":true],to:web)
    }
    func disarmDropTarget() {
        let wasArmed=dropArmed
        dropArmed=false;dropHovering=false;dropView?.isHidden=true
        if wasArmed {
            send(["type":"dropTarget","active":false],to:web)
            if !expanded && !arming { panel.ignoresMouseEvents=true;panel.orderOut(nil) }
            else { updatePointerHitTest() }
        }
    }
    func handleDropHover(_ active:Bool) {
        dropHovering=active
        send(["type":"dropTarget","active":active],to:web)
        if active && !expanded { reveal(focus:false) }
        if !active && NSEvent.pressedMouseButtons==0 { disarmDropTarget();scheduleDismiss() }
    }
    func handleDroppedPayloads(_ payloads:[DroppedPayload]) {
        disarmDropTarget()
        var added=false
        for payload in payloads {
            do {
                switch payload {
                case let .image(pngData,title,fileStem,width,height,thumbnail):
                    let item=try store.addPNG(pngData,title:title,display:displayID(activeScreen),width:width,height:height,fileStem:fileStem)
                    if !thumbnail.isEmpty { previews[item.fileURL]=thumbnail }
                    added=true
                case let .text(text):
                    try store.addText(text,display:displayID(activeScreen))
                    added=true
                }
            } catch { self.error(error) }
        }
        if added { arrived() }
    }
    func pointerMoved(_ event:NSEvent) {
        lastMouse=event
        updateTrayPointer()
        let buttons=NSEvent.pressedMouseButtons
        if buttons == 0 && dropArmed { disarmDropTarget() }
        if (buttons & 1) != 0 && !dragging, let screen=screenAtPointer() {
            let dragPB=NSPasteboard(name:.drag)
            let point=NSEvent.mouseLocation
            if dragPB.changeCount != lastDragCount || dropArmed {
                lastDragCount=dragPB.changeCount
                if point.y >= screen.frame.maxY - 6 {
                    armDropTarget(on:screen)
                    return
                } else if dropArmed && !dropHovering && point.y < screen.visibleFrame.maxY - 220 {
                    disarmDropTarget()
                }
            }
        }
        if expanded { updatePointerFeedback();if keepOpenAtPointer() { dismiss?.invalidate() } else if dismiss?.isValid != true { scheduleDismiss() };return }
        guard buttons==0,let screen=screenAtPointer() else{cancelArming();previousEdge=false;return}
        let point=NSEvent.mouseLocation,atEdge=point.y>=screen.frame.maxY-2
        if atEdge && !previousEdge && canReveal(on:screen) {
            hover?.invalidate();currentScreen=screen;hideWork?.cancel();arming=true;sizePanel();panel.ignoresMouseEvents=true;panel.orderFrontRegardless();state()
            hover=Timer.scheduledTimer(withTimeInterval:0.5,repeats:false){ [weak self] _ in
                guard let self else{return}
                guard NSEvent.mouseLocation.y>=screen.frame.maxY-2,self.canReveal(on:screen) else{self.cancelArming();return};self.reveal(focus:false)
            }
        } else if !atEdge { cancelArming() }
        previousEdge=atEdge
    }
    func cancelArming() {
        hover?.invalidate()
        guard arming else{return};arming=false;state()
        if !expanded {panel.orderOut(nil)}
    }
    func updatePointerFeedback(at screenPoint:NSPoint=NSEvent.mouseLocation) {
        let point=panel.convertPoint(fromScreen:screenPoint)
        let local=web.convert(point,from:nil),inside=web.bounds.contains(local)
        updatePointerHitTest(at:screenPoint)
        guard inside || pointerInside else{return}
        let now=ProcessInfo.processInfo.systemUptime
        if inside && now-lastPointerUpdate<1.0/60 {return}
        lastPointerUpdate=now;pointerInside=inside
        // Nonactivating panels need hover feedback while another application is key.
        send(["type":"pointer","x":inside ? local.x as Any:NSNull(),"y":inside ? (web.isFlipped ? local.y:web.bounds.height-local.y) as Any:NSNull()],to:web)
    }
    func updatePointerHitTest(at screenPoint:NSPoint=NSEvent.mouseLocation) {
        guard expanded,!dragging,!dropArmed else{return}
        let local=web.convert(panel.convertPoint(fromScreen:screenPoint),from:nil)
        let point=NSPoint(x:local.x,y:web.isFlipped ? local.y:web.bounds.height-local.y)
        let hit=cardHitAreas.contains { area in
            let dx=point.x-area.center.x,dy=point.y-area.center.y
            let x=dx*cos(area.angle)+dy*sin(area.angle),y = -dx*sin(area.angle)+dy*cos(area.angle)
            // Include the website's remove button, which protrudes from the card.
            return abs(x)<=area.size.width/2+12 && abs(y)<=area.size.height/2+12
        }
        panel.ignoresMouseEvents = !hit
    }
    func configureClipboardIntake() {
        if clipboardIntake==nil {
            let intake=ClipboardIntake(clipboard:testing ? NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")):.general);clipboardIntake=intake
            intake.onImage={ [weak self] payload in
                guard let self else{return}
                do {
                    self.chooseScreenIfHidden()
                    let item=try self.store.addPNG(payload.pngData,title:payload.title,display:self.displayID(self.activeScreen),width:payload.width,height:payload.height)
                    if !payload.thumbnailDataURI.isEmpty { self.previews[item.fileURL]=payload.thumbnailDataURI }
                    self.arrived()
                }catch{self.error(error)}
            }
        }
        if preferences.value.collectImages {clipboardIntake?.start()}else{clipboardIntake?.stop()}
    }
    func sendPreferences(to view:WKWebView) {
        guard let data=try? JSONEncoder().encode(preferences.value),let value=try? JSONSerialization.jsonObject(with:data) else{return}
        let changes=(try? JSONSerialization.jsonObject(with:JSONEncoder().encode(shortcutChanges))) ?? []
        send(["type":"preferences","value":value,"platform":"macos","shortcutChanges":changes,"version":currentVersion],to:view)
    }
    // Re-register both bindings before showing settings, including shortcuts
    // claimed by another application since SnapSlot started.
    func refreshShortcutAvailability() {
        guard let hotkeys else{return}
        do {
            let previous=preferences.value,result=try hotkeys.resolve(previous)
            if result.preferences != previous {
                do {try preferences.save(result.preferences)}catch{try? hotkeys.apply(previous);throw error}
            }
            shortcutChanges.removeAll {change in result.changes.contains(where:{$0.target==change.target})}
            shortcutChanges.append(contentsOf:result.changes)
            for view in [web,settingsWeb,trayWeb].compactMap({$0}) {sendPreferences(to:view)}
        } catch {self.error(error)}
    }
    func applyLaunchAtLogin(_ enabled:Bool) {
        guard !testing else{return}
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval { try SMAppService.mainApp.unregister() }
            }
        } catch {
            self.error(NSError(domain:"SnapSlot.LoginItem",code:1,userInfo:[NSLocalizedDescriptionKey:"err.launchAtLogin"]))
        }
    }
    func applyDockVisibility(_ visible:Bool) {
        guard !testing else{return}
        NSApp.setActivationPolicy(visible ? .regular : .accessory)
        if settings != nil {
            DispatchQueue.main.async { [weak self] in self?.presentSettings() }
        }
    }
    func savePreferences(_ next:AppPreferences,editing:ShortcutTarget? = nil) throws {
        let old=preferences.value
        var effective=next,changes:[ShortcutChange]=[]
        if let hotkeys,recordingShortcut || next.textShortcut != old.textShortcut || next.openShortcut != old.openShortcut {
            let result=try hotkeys.resolve(next,editing:editing);effective=result.preferences;changes=result.changes
        } else {try next.validate()}
        do{try preferences.save(effective)}catch{try? hotkeys?.apply(old);throw error}
        recordingShortcut=false;shortcutRecording.end()
        shortcutChanges.removeAll {change in change.target==editing || changes.contains(where:{$0.target==change.target}) || (change.target == .text && next.textShortcut != old.textShortcut) || (change.target == .open && next.openShortcut != old.openShortcut)}
        shortcutChanges.append(contentsOf:changes)
        if effective.launchAtLogin != old.launchAtLogin { applyLaunchAtLogin(effective.launchAtLogin) }
        if effective.showInDock != old.showInDock { applyDockVisibility(effective.showInDock) }
        configureClipboardIntake();lastError=nil;if !testing{setupMenu()}
        for view in [web,settingsWeb,trayWeb].compactMap({$0}) {sendPreferences(to:view)}
        state()
    }
    func finishShortcutRecording(cancelled:Bool=true) {
        guard recordingShortcut else{shortcutRecording.end();return}
        if cancelled,let settingsWeb {send(["type":"recordingCancelled"],to:settingsWeb)}
        do {try savePreferences(preferences.value)}catch{recordingShortcut=false;shortcutRecording.end();self.error(error)}
    }
    #if !APP_STORE
    func restoreUpdateHandoff(appData:URL,from supplied:String?=nil) throws {
        guard let path=supplied ?? argument("--restore-session") else{return}
        let directory=URL(fileURLWithPath:path,isDirectory:true).resolvingSymlinksInPath()
        let allowed=appData.appendingPathComponent("UpdateHandoffs",isDirectory:true).resolvingSymlinksInPath()
        guard directory.deletingLastPathComponent()==allowed,UUID(uuidString:directory.lastPathComponent) != nil else{return}
        let manifest=try JSONDecoder().decode([String].self,from:Data(contentsOf:directory.appendingPathComponent("manifest.json")))
        for name in manifest {
            guard name==URL(fileURLWithPath:name).lastPathComponent else{throw StoreError.invalidImage}
            let url=directory.appendingPathComponent(name).resolvingSymlinksInPath()
            guard url.deletingLastPathComponent()==directory else{throw StoreError.invalidImage}
            if url.pathExtension=="txt" {try store.addText(String(contentsOf:url,encoding:.utf8),display:displayID(activeScreen))}
            else if url.pathExtension=="png" {try store.addPNG(Data(contentsOf:url),title:label("Image","图片"),display:displayID(activeScreen))}
            else {throw StoreError.invalidImage}
        }
        // Retain a recovery copy until the updated app exits normally.
        restoredHandoff=directory
    }
    #endif
    func startPointerObservation() {
        globalMonitor=NSEvent.addGlobalMonitorForEvents(matching:[.mouseMoved,.leftMouseDragged,.rightMouseDragged,.leftMouseDown,.rightMouseDown,.leftMouseUp]){ [weak self] event in
            if event.type == .leftMouseUp { self?.disarmDropTarget() }
            if event.type == .leftMouseDown || event.type == .rightMouseDown {self?.closeTray();self?.scheduleDismiss()}else{self?.pointerMoved(event)}
        }
        startLocalObservation()
    }
    func startLocalObservation() {
        guard localMonitor==nil else{return}
        localMonitor=NSEvent.addLocalMonitorForEvents(matching:[.mouseMoved,.leftMouseDown,.leftMouseUp,.leftMouseDragged,.rightMouseDragged,.keyDown,.keyUp,.flagsChanged]){ [weak self] event in
            if let self,self.recordingShortcut,self.settings?.isKeyWindow==true,event.window===self.settings {
                if event.type == .keyDown || event.type == .keyUp {if let view=self.settingsWeb {self.send(self.shortcutRecording.keyMessage(event),to:view)};return nil}
                if event.type == .flagsChanged {return nil}
            }
            if event.type == .leftMouseDown,event.window===self?.settings {self?.settingsMouseDown=event}
            if event.type == .leftMouseDown,let self,let window=event.window {
                for (id,var session) in self.floats where session.panel===window {
                    session.mouseDown=event;self.floats[id]=session
                }
            }
            if event.type == .leftMouseUp {
                self?.settingsMouseDown=nil
                if let self {
                    for (id,var session) in self.floats { session.mouseDown=nil;self.floats[id]=session }
                    self.disarmDropTarget()
                }
            }
            if let self,let tray=self.trayPanel,event.type == .leftMouseDown,event.window !== tray {self.closeTray()}
            if event.type == .keyDown {self?.dismiss?.invalidate()}else{self?.pointerMoved(event)};return event
        }
    }
    @objc func screenChanged() { currentScreen=screenAtPointer() ?? NSScreen.main;if expanded { sizePanel();state() } }
    @objc func willSleep() { collapse() }
    func floatID(for view:WKWebView) -> String? { floats.first(where:{$0.value.web===view})?.key }
    func sendFloatNote(id:String) {
        guard let session=floats[id],let item=try? store.item(id:id),readyViews.contains(ObjectIdentifier(session.web)) else{return}
        var payload:[String:Any]=["id":item.id,"kind":item.kind,"title":item.title]
        if let text=item.text { payload["text"]=text } else { payload["preview"]=preview(item.fileURL) }
        if let w=item.width { payload["width"]=w }
        if let h=item.height { payload["height"]=h }
        send(["type":"floatNote","item":payload,"appearance":appearance,"locale":locale,"reducedMotion":NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,"platform":"macos","opacity":session.opacity],to:session.web)
        if item.kind=="image" { loadFullPreview(for:item,into:session.web) }
    }
    func syncFloats() {
        for (id,session) in floats {
            session.material.isHidden = (appearance == "paper")
            session.material.appearance=NSAppearance(named:appearance=="graphite" ? .darkAqua:.aqua)
            sendFloatNote(id:id)
        }
    }
    func roundedMask(radius:CGFloat) -> NSImage {
        let side=radius*2+1
        let mask=NSImage(size:NSSize(width:side,height:side),flipped:false){rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius).fill()
            return true
        }
        mask.capInsets=NSEdgeInsets(top:radius,left:radius,bottom:radius,right:radius)
        mask.resizingMode = .stretch
        return mask
    }
    func openFloat(id:String) throws {
        let item=try store.item(id:id)
        if let existing=floats[id] {
            existing.panel.orderFrontRegardless();return
        }
        if floats.count >= 8,let oldest=floats.keys.first { closeFloat(id:oldest) }
        startLocalObservation()
        let screen=activeScreen.visibleFrame
        let size:NSSize
        if item.kind=="image",let w=item.width,let h=item.height,w>0,h>0 {
            let aspect=CGFloat(w)/CGFloat(h)
            let targetW=min(420,max(240,CGFloat(w)/2))
            let targetH=min(380,max(160,targetW/aspect))+32
            size=NSSize(width:targetW,height:targetH)
        } else {
            size=item.kind=="image" ? NSSize(width:340,height:260) : NSSize(width:320,height:220)
        }
        let offset=CGFloat(floats.count%5)*26
        let origin=NSPoint(
            x:min(max(screen.midX-size.width/2+offset,screen.minX+16),screen.maxX-size.width-16),
            y:min(max(screen.maxY-size.height-180-offset,screen.minY+24),screen.maxY-size.height-24)
        )
        let floatPanel=NotePanel(contentRect:NSRect(origin:origin,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        floatPanel.keyboardAccess=true;floatPanel.isFloatingPanel=true;floatPanel.hidesOnDeactivate=false
        floatPanel.backgroundColor = .clear;floatPanel.isOpaque=false;floatPanel.hasShadow=true
        floatPanel.level = .floating;floatPanel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        floatPanel.isReleasedWhenClosed=false;floatPanel.title=item.title;floatPanel.delegate=self
        let container=NSView(frame:NSRect(origin:.zero,size:size));container.wantsLayer=true;container.layer?.cornerRadius=14;container.layer?.masksToBounds=true
        let material=NSVisualEffectView(frame:container.bounds);material.autoresizingMask=[.width,.height]
        material.material = .hudWindow;material.blendingMode = .behindWindow;material.state = .active
        material.appearance=NSAppearance(named:appearance=="graphite" ? .darkAqua:.aqua)
        material.wantsLayer=true;material.layer?.cornerRadius=14;material.layer?.masksToBounds=true;material.maskImage=roundedMask(radius:14)
        material.isHidden = (appearance == "paper")
        let view=makeWebView(mode:"float")
        view.frame=container.bounds;view.autoresizingMask=[.width,.height]
        view.wantsLayer=true;view.layer?.cornerRadius=14;view.layer?.masksToBounds=true
        container.addSubview(material);container.addSubview(view)
        floatPanel.contentView=container
        floats[id]=FloatSession(id:id,panel:floatPanel,web:view,material:material,opacity:1.0,mouseDown:nil)
        floatPanel.orderFrontRegardless()
    }
    func closeFloat(id:String) {
        guard let session=floats.removeValue(forKey:id) else{return}
        readyViews.remove(ObjectIdentifier(session.web))
        sentItems.removeValue(forKey:ObjectIdentifier(session.web))
        session.web.configuration.userContentController.removeScriptMessageHandler(forName:"snapslot")
        session.panel.orderOut(nil);session.panel.close()
    }
    func closeAllFloats() {
        for id in Array(floats.keys) { closeFloat(id:id) }
    }
    func resizeFloat(id:String,delta:Double) {
        guard let session=floats[id] else{return}
        let factor:CGFloat = delta > 0 ? 1.08 : (1.0/1.08)
        let current=session.panel.frame
        let newW=min(max(current.width*factor,180),960)
        let newH=min(max(current.height*factor,120),720)
        let next=NSRect(x:current.midX-newW/2,y:current.midY-newH/2,width:newW,height:newH)
        session.panel.setFrame(next,display:true)
    }
    func setFloatOpacity(id:String,opacity:Double) {
        guard var session=floats[id] else{return}
        let clamped=min(max(opacity,0.5),1.0)
        session.opacity=clamped;floats[id]=session
        session.panel.alphaValue=CGFloat(clamped)
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage) {
        guard message.frameInfo.isMainFrame,let view=message.webView,
              view===web || view===settingsWeb || view===trayWeb || floatID(for:view) != nil,
              let value=message.body as? [String:Any],let type=value["type"] as? String else{return}
        do {
            switch type {
            case "uiError":
                if testing {fatal(StoreError.invalidConfiguration(value["message"] as? String ?? "Offline UI failed"))}
            case "ready":
                readyViews.insert(ObjectIdentifier(view));sentItems[ObjectIdentifier(view)]=[]
                if let fid=floatID(for:view) { sendFloatNote(id:fid);return }
                state()
                if view===web || view===settingsWeb || view===trayWeb {sendPreferences(to:view)}
                if view===trayWeb {updateTrayPointer()}
                if let lastError {send(["type":"error","message":lastError],to:view)}
                if testing && view===web { DispatchQueue.main.asyncAfter(deadline:.now()+0.8){if self.argument("--status-icon-check") != nil {self.checkStatusIcon()}else if self.argument("--dock-menu-check") != nil {self.checkDockMenu()}else{self.smoke()}} }
            case "collapse":collapse()
            case "closePreview":previewing=false;sizePanel();state();scheduleDismiss()
            case "beginCompose":
                if view===web { composing=true;previewing=false;reveal(focus:true) }
            case "endCompose":
                if view===web { composing=false;sizePanel();state();scheduleDismiss() }
            case "createText":
                if view===web,let text=value["text"] as? String {
                    composing=false
                    chooseScreenIfHidden();try store.addText(text,display:displayID(activeScreen))
                    arrived()
                }
            case "updateText":
                if view===web,let id=value["id"] as? String,let text=value["text"] as? String {
                    let updated=try store.updateText(id:id,text:text)
                    for key in Array(sentItems.keys) { sentItems[key]?.remove(updated.id) }
                    state()
                }
            case "copyText":
                if let text=value["text"] as? String,!text.isEmpty,text.utf8.count<=65536 {
                    let clipboard=testing ? NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")):NSPasteboard.general
                    clipboard.clearContents();clipboard.setString(text,forType:.string);clipboardIntake?.ignoreCurrentClipboard()
                }
            case "collectText":if view===web,let text=value["text"] as? String {previewing=false;pinSelection(text)}
            case "dragText":if view===web,let text=value["text"] as? String,!text.isEmpty,text.utf8.count<=65536 {try beginTextDrag(text)}
            case "preview":if view===web,let id=value["id"] as? String {
                let item=try store.item(id:id)
                previewing=true;composing=false;reveal(focus:true)
                loadFullPreview(for:item,into:web)
            }
            case "ocr":
                if let id=value["id"] as? String {
                    let item=try store.item(id:id)
                    guard item.kind=="image" else{return}
                    TextRecognition.recognize(fileURL:item.fileURL) { [weak self,weak view] result in
                        guard let self,let view,self.readyViews.contains(ObjectIdentifier(view)) else{return}
                        switch result {
                        case .success(let text):
                            if text.isEmpty {
                                self.send(["type":"ocrResult","id":id,"text":"","error":self.label("err.ocrEmpty","图片中未识别到文字。")],to:view)
                            } else {
                                self.send(["type":"ocrResult","id":id,"text":text],to:view)
                            }
                        case .failure:
                            self.send(["type":"ocrResult","id":id,"text":"","error":self.label("err.ocrFailed","文字识别失败，请稍后重试。")],to:view)
                        }
                    }
                }
            case "float":
                if let id=value["id"] as? String { previewing=false;sizePanel();try openFloat(id:id);state();scheduleDismiss() }
            case "closeFloat":
                if let id=value["id"] as? String { closeFloat(id:id) }
            case "moveFloat":
                if let id=value["id"] as? String,let session=floats[id],let event=session.mouseDown,NSEvent.pressedMouseButtons & 1 != 0 {
                    session.panel.performDrag(with:event)
                }
            case "resizeFloat":
                if let id=value["id"] as? String,let delta=value["delta"] as? Double,delta.isFinite { resizeFloat(id:id,delta:delta) }
            case "setFloatOpacity":
                if let id=value["id"] as? String,let opacity=value["opacity"] as? Double,opacity.isFinite { setFloatOpacity(id:id,opacity:opacity) }
            case "openPrivacy":
                if view===settingsWeb {openPrivacy()}
            #if !APP_STORE
            case "checkUpdates":
                if view===settingsWeb {
                    if testing {
                        send(["type":"updateStatus","value":["status":"upToDate","currentVersion":currentVersion,"latestVersion":"v\(currentVersion)"]],to:view)
                    } else {
                        UpdateChecker.check(currentVersion:currentVersion) { [weak self,weak view] outcome in
                            guard let self,let view,self.readyViews.contains(ObjectIdentifier(view)) else{return}
                            var payload:[String:Any]=["status":outcome.status,"currentVersion":outcome.currentVersion]
                            if let latest=outcome.latestVersion { payload["latestVersion"]=latest }
                            if let releaseUrl=outcome.releaseUrl { payload["releaseUrl"]=releaseUrl }
                            if outcome.status=="error" { payload["message"]=self.label("err.updateFailed","检查更新失败，请稍后重试。") }
                            self.send(["type":"updateStatus","value":payload],to:view)
                        }
                    }
                }
            case "openUrl":
                if let raw=value["url"] as? String,let url=UpdateChecker.isAllowedExternalURL(raw),!testing {
                    NSWorkspace.shared.open(url)
                }
            #endif
            case "pin":pinNotes()
            case "unpin":collapse()
            case "openPreferences":closeTray();openSettings(mode:"preferences")
            case "quit":if view===trayWeb {quit()}
            case "setAppearance":
                guard let next=value["value"] as? String,["glass","paper","graphite"].contains(next) else{return}
                appearance=next;if !testing {UserDefaults.standard.set(next,forKey:"websiteAppearance")};state()
            case "setLocale":
                guard let next=value["value"] as? String,locales.contains(next) else{return}
                locale=next;if !testing {UserDefaults.standard.set(next,forKey:"locale");setupMenu()};state()
            case "clearNotes":store.clear();previews.removeAll();closeAllFloats();state()
            case "surfaces":if view===web,let surfaces=value["surfaces"] as? [[String:Any]] {updateMaterials(surfaces)}
            case "moveWindow":if view===settingsWeb,let event=settingsMouseDown,NSEvent.pressedMouseButtons & 1 != 0,let settings {
                let before=settings.frame.origin;settings.performDrag(with:event)
                if testing {print("CHECK: settings drag \(NSStringFromPoint(before)) -> \(NSStringFromPoint(settings.frame.origin))");fflush(stdout)}
            }
            case "close":if view===trayWeb {closeTray()}else{closeSettings()}
            case "savePreferences":guard view===settingsWeb || view===trayWeb,let settings=value["value"] else{return};let next=try JSONDecoder().decode(AppPreferences.self,from:JSONSerialization.data(withJSONObject:settings));try savePreferences(next,editing:ShortcutTarget(rawValue:value["editingShortcut"] as? String ?? ""))
            case "beginShortcutRecording":if view===settingsWeb,!recordingShortcut {
                do {refreshShortcutAvailability();try shortcutRecording.begin();recordingShortcut=true;hotkeys?.suspend();send(["type":"recordingReady"],to:view)}
                catch {send(["type":"recordingCancelled"],to:view);throw error}
            }
            case "endShortcutRecording":if view===settingsWeb {finishShortcutRecording(cancelled:false)}
            case "minimizePreferences":if view===settingsWeb {settings?.miniaturize(nil)}
            case "resizePreferences":if view===settingsWeb,let height=value["height"] as? Double,height.isFinite,height>=350,height<=860 {resizeSettings(height:height)}
            case "copy","remove","drag":
                guard let id=value["id"] as? String else{return};let item=try store.item(id:id)
                if type=="remove" {previewing=false;sizePanel();closeFloat(id:id);store.remove(id:id);previews.removeValue(forKey:item.fileURL);state()}
                else if type=="copy" {try copy(item);send(["type":"copied","id":id],to:view)}
                else {try beginDrag(item)}
            default:break
            }
        } catch {self.error(error)}
    }
    func copy(_ item:InboxItem) throws {
        let clipboard=testing ? NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")):NSPasteboard.general;clipboard.clearContents()
        defer{clipboardIntake?.ignoreCurrentClipboard()}
        if let text=item.text {clipboard.setString(text,forType:.string)} else {
            let data=try Data(contentsOf:item.fileURL);clipboard.setData(data,forType:.png)
            if let image=NSImage(data:data),let tiff=image.tiffRepresentation {clipboard.setData(tiff,forType:.tiff)}
        }
    }
    func beginDrag(_ item:InboxItem) throws {
        guard let event=lastMouse else{return}
        #if APP_STORE
        let writer=NoteFilePromise(item:item)
        #else
        let writer=NSPasteboardItem();writer.setString(item.fileURL.absoluteString,forType:.fileURL)
        if let text=item.text {writer.setString(text,forType:.string)}
        #endif
        let draggingItem=NSDraggingItem(pasteboardWriter:writer)
        let image=NSImage(contentsOf:item.fileURL) ?? NSImage(systemSymbolName:"doc.text",accessibilityDescription:item.title)!
        let point=web.convert(event.locationInWindow,from:nil)
        draggingItem.setDraggingFrame(NSRect(x:point.x-50,y:point.y-35,width:100,height:70),contents:image)
        dragging=true;dismiss?.invalidate();web.beginDraggingSession(with:[draggingItem],event:event,source:web)
    }
    func arrived() {
        let live=Set(store.items.map{$0.fileURL});previews=previews.filter{live.contains($0.key)}
        reveal(focus:false,peek:true)
    }
    func beginTextDrag(_ text:String) throws {
        guard let event=lastMouse else{return}
        let writer=NSPasteboardItem();writer.setString(text,forType:.string)
        let item=NSDraggingItem(pasteboardWriter:writer),point=web.convert(event.locationInWindow,from:nil)
        item.setDraggingFrame(NSRect(x:point.x-40,y:point.y-20,width:80,height:40),contents:NSImage(systemSymbolName:"doc.text",accessibilityDescription:nil))
        dragging=true;dismiss?.invalidate();web.beginDraggingSession(with:[item],event:event,source:web)
    }
    func pinNotes() {
        if !expanded {reveal(focus:false)}
        pinned=true;dismiss?.invalidate();state();if !testing {setupMenu()}
    }
    func collectSelectedText() {
        guard !collectingText else{return}
        #if APP_STORE
        // This action is labelled as collecting copied text in the store UI.
        collectCopiedText()
        #else
        if NSWorkspace.shared.frontmostApplication?.processIdentifier==ProcessInfo.processInfo.processIdentifier {
            web.evaluateJavaScript("window.getSelection().toString()") {[weak self] value,_ in if let text=value as? String,!text.isEmpty {self?.pinSelection(text)}};return
        }
        guard let front=NSWorkspace.shared.frontmostApplication else{return}
        let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            selectionError(label("err.accessibility","请在系统设置 → 隐私与安全性 → 辅助功能中允许 RimNote，然后再按快捷键。"));return
        }
        var focused:CFTypeRef?
        let application=AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(application,0.5)
        AXUIElementCopyAttributeValue(application,kAXFocusedUIElementAttribute as CFString,&focused)
        if let focused,CFGetTypeID(focused)==AXUIElementGetTypeID() {
            let element=unsafeBitCast(focused,to:AXUIElement.self)
            AXUIElementSetMessagingTimeout(element,0.5)
            var subrole:CFTypeRef?;AXUIElementCopyAttributeValue(element,kAXSubroleAttribute as CFString,&subrole)
            if subrole as? String==kAXSecureTextFieldSubrole as String {selectionError(label("err.selectOrdinary","请先选中普通文字（不支持密码框）。"));return}
            var selected:CFTypeRef?
            let result=AXUIElementCopyAttributeValue(element,kAXSelectedTextAttribute as CFString,&selected)
            if result == .success,let text=selected as? String {
                if !text.isEmpty {pinSelection(text)}else{selectionError(label("err.selectText","请先选中需要收取的文字。"))};return
            }
        }
        // Some editors expose selection only through their normal Copy command.
        // Wait for the user's shortcut modifiers to lift; never paste stale clipboard text.
        collectingText=true;let target=front.processIdentifier
        Task { @MainActor in
            defer{collectingText=false}
            for _ in 0..<30 {
                if NSEvent.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty{break}
                try? await Task.sleep(nanoseconds:50_000_000)
            }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier==target,NSEvent.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty else{return}
            let clipboard=NSPasteboard.general,previous=clipboard.changeCount
            guard let source=CGEventSource(stateID:.hidSystemState),let down=CGEvent(keyboardEventSource:source,virtualKey:8,keyDown:true),let up=CGEvent(keyboardEventSource:source,virtualKey:8,keyDown:false) else{return}
            down.flags = .maskCommand;up.flags = .maskCommand;down.post(tap:.cghidEventTap);up.post(tap:.cghidEventTap)
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds:50_000_000)
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier==target else{return}
                if clipboard.changeCount != previous,let text=clipboard.string(forType:.string),!text.isEmpty {pinSelection(text);return}
            }
            selectionError(label("err.noTextCopied","没有收到选中文字，请先选中需要的文字再试一次。"))
        }
        #endif
    }
    func pinSelection(_ text:String) {
        do {
            guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,text.utf8.count<=65536 else{throw StoreError.invalidText}
            chooseScreenIfHidden();try store.addText(text,display:displayID(activeScreen))
            let clipboard=testing ? NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")):NSPasteboard.general
            clipboard.clearContents();clipboard.setString(text,forType:.string);clipboardIntake?.ignoreCurrentClipboard();arrived()
        }catch{selectionError(error.localizedDescription)}
    }
    func selectionError(_ message:String){arrived();error(NSError(domain:"SnapSlot.Selection",code:1,userInfo:[NSLocalizedDescriptionKey:message]))}
    func openSettings(mode:String) {
        startLocalObservation()
        if !recordingShortcut {refreshShortcutAvailability()}
        dismiss?.invalidate();hover?.invalidate();chooseScreenIfHidden()
        if settings != nil {if settingsMode==mode {presentSettings();return};closeSettings()}
        previousApplication=NSWorkspace.shared.frontmostApplication
        let size=NSSize(width:420,height:442)
        let window=NotePanel(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless,.miniaturizable],backing:.buffered,defer:false)
        window.keyboardAccess=true;window.isFloatingPanel=false;window.hidesOnDeactivate=false
        window.backgroundColor = .clear;window.isOpaque=false;window.hasShadow=true;window.appearance=NSAppearance(named:.aqua)
        window.title=label("Settings","设置");window.isReleasedWhenClosed=false
        window.delegate=self;settings=window;settingsMode="preferences";settingsWeb=makeWebView(mode:"preferences")
        let background=SettingsSurface(frame:NSRect(origin:.zero,size:size));background.material = .popover;background.blendingMode = .behindWindow;background.state = .active
        background.onDragBegan={ [weak self] in self?.finishShortcutRecording() }
        background.onDragEnded={ [weak self] before,after in if self?.testing==true {print("CHECK: native settings drag \(NSStringFromPoint(before)) -> \(NSStringFromPoint(after))");fflush(stdout)} }
        background.wantsLayer=true;background.layer?.cornerRadius=16;background.layer?.masksToBounds=true
        background.maskImage=roundedMask(radius:16)
        settingsWeb!.frame=background.bounds;settingsWeb!.autoresizingMask=[.width,.height];background.addSubview(settingsWeb!);window.contentView=background
        settingsWeb!.wantsLayer=true;settingsWeb!.layer?.cornerRadius=16;settingsWeb!.layer?.masksToBounds=true
        window.center();presentSettings()
    }
    func presentSettings() {
        guard let settings else{return}
        NSApp.activate(ignoringOtherApps:true)
        if settings.isMiniaturized {settings.deminiaturize(nil)}
        settings.level=NSWindow.Level(rawValue:panel.level.rawValue+1)
        settings.makeKeyAndOrderFront(nil)
        if let settingsWeb {settings.makeFirstResponder(settingsWeb)}
        scheduleDismiss()
    }
    func resizeSettings(height:Double) {
        guard let settings else{return}
        let screen=settings.screen?.visibleFrame ?? activeScreen.visibleFrame
        var frame=settings.frame
        let next=min(max(442,height),max(350,screen.height-24))
        guard abs(frame.height-next)>1 else{return}
        frame.origin.y=max(screen.minY+12,frame.maxY-next);frame.size.height=next
        settings.setFrame(frame,display:true)
    }
    func closeSettings() {settings?.close()}
    func windowDidDeminiaturize(_ notification:Notification) {
        if let window=notification.object as? NSWindow,window===settings {presentSettings()}
    }
    func windowDidBecomeKey(_ notification:Notification) {
        if let window=notification.object as? NSWindow,window===settings {window.level=NSWindow.Level(rawValue:panel.level.rawValue+1)}
    }
    func windowDidResignKey(_ notification:Notification) {
        if let window=notification.object as? NSWindow,window===settings {window.level = .normal;finishShortcutRecording()}
        if let window=notification.object as? NSWindow,window===panel {panel.keyboardAccess=false;scheduleDismiss()}
    }
    func windowWillClose(_ notification:Notification) {
        if let window=notification.object as? NSWindow,let fid=floats.first(where:{$0.value.panel===window})?.key {
            closeFloat(id:fid);return
        }
        guard let window=notification.object as? NSWindow,window===settings else{return}
        finishShortcutRecording()
        if let settingsWeb {readyViews.remove(ObjectIdentifier(settingsWeb));sentItems.removeValue(forKey:ObjectIdentifier(settingsWeb));settingsWeb.configuration.userContentController.removeScriptMessageHandler(forName:"snapslot")}
        settingsWeb=nil;settings=nil;settingsMode="";previousApplication?.activate(options:[]);scheduleDismiss()
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error) {if testing {fatal(error)}}
    func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error) {if testing {fatal(error)}}
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView) {readyViews.remove(ObjectIdentifier(webView));sentItems.removeValue(forKey:ObjectIdentifier(webView));webView.reload()}
    func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
        guard let url=navigationAction.request.url,url.isFileURL,url.standardizedFileURL.path.hasPrefix(uiRoot.standardizedFileURL.path+"/") else{decisionHandler(.cancel);return};decisionHandler(.allow)
    }
    func brandIcon() -> NSImage? {
        Bundle.main.url(forResource:"BrandIcon",withExtension:"png").flatMap{NSImage(contentsOf:$0)}
    }
    func writeStartupDiagnostics() {
        guard let output=argument("--startup-diagnostics") else{return}
        let window=status?.button?.window
        let value:[String:Any]=["bundle":Bundle.main.bundleURL.path,"version":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") ?? "","build":Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") ?? "","statusVisible":status?.isVisible ?? false,"statusWindowVisible":window?.isVisible ?? false,"statusFrame":window.map{NSStringFromRect($0.frame)} ?? "","brandIconLoaded":brandIcon() != nil,"statusImageLoaded":status?.button?.image != nil,"statusOnScreen":window.map{window in NSScreen.screens.contains{$0.frame.intersects(window.frame)}} ?? false]
        do {try JSONSerialization.data(withJSONObject:value,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:output),options:.atomic)}catch{fputs("SnapSlot diagnostics: \(error)\n",stderr)}
    }
    func setupMenu() {
        if status==nil {
            let item=NSStatusBar.system.statusItem(withLength:28)
            item.autosaveName="SnapSlot.MenuBar";item.behavior=[];item.isVisible=true
            status=item
        }
        status?.isVisible=true
        statusSymbolPinned=nil
        status?.button?.imagePosition = .imageOnly;status?.button?.imageScaling = .scaleNone
        status?.button?.toolTip="边签 · RimNote";status?.button?.setAccessibilityLabel("边签 RimNote")
        updateStatusIndicator()
        status?.button?.setAccessibilityIdentifier("SnapSlot.MenuBar")
        status?.menu=nil;status?.button?.target=self;status?.button?.action=#selector(toggleTray)
        status?.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        let menu=controlsMenu(includeShow:false,includeQuit:true)
        let main=NSMenu(),applicationItem=NSMenuItem(title:"RimNote",action:nil,keyEquivalent:"")
        let applicationMenu=menu.copy() as! NSMenu
        if let quit=applicationMenu.items.last {quit.keyEquivalent="q"}
        applicationItem.submenu=applicationMenu;main.addItem(applicationItem)
        let editItem=NSMenuItem(title:label("Edit","编辑"),action:nil,keyEquivalent:"");let edit=NSMenu(title:editItem.title)
        for(title,action,key) in [(label("Undo","撤销"),Selector(("undo:")),"z"),(label("Cut","剪切"),#selector(NSText.cut(_:)),"x"),(label("Copy","复制"),#selector(NSText.copy(_:)),"c"),(label("Paste","粘贴"),#selector(NSText.paste(_:)),"v"),(label("Select All","全选"),#selector(NSText.selectAll(_:)),"a")] {edit.addItem(NSMenuItem(title:title,action:action,keyEquivalent:key))}
        editItem.submenu=edit;main.addItem(editItem);NSApp.mainMenu=main
    }
    func controlsMenu(includeShow:Bool,includeQuit:Bool) -> NSMenu {
        let menu=NSMenu()
        func item(_ title:String,_ action:Selector,state:NSControl.StateValue?=nil) {
            let entry=NSMenuItem(title:title,action:action,keyEquivalent:"");entry.target=self
            if let state {entry.state=state};menu.addItem(entry)
        }
        if includeShow {item(label("Show notes","展开便签"),#selector(showNotes))}
        item(label("Settings","设置")+"…",#selector(openPreferences));menu.addItem(.separator())
        item(label("Automatically collect clipboard images","自动收取剪贴板图片"),#selector(toggleImageIntake),state:preferences.value.collectImages ? .on:.off)
        item(label("Pin notes","固定便签"),#selector(togglePinned),state:pinned ? .on:.off)
        if includeQuit {menu.addItem(.separator());item(label("Quit SnapSlot","退出边签"),#selector(quit))}
        return menu
    }
    func applicationDockMenu(_ sender:NSApplication) -> NSMenu? {
        // Build from live state each time Dock asks; the system supplies Options/Hide/Quit.
        guard preferences != nil else{return nil}
        return controlsMenu(includeShow:true,includeQuit:false)
    }
    func updateStatusIndicator() {
        guard let button=status?.button else{return}
        if button.image == nil || statusSymbolPinned != pinned || button.image!.size != button.bounds.size {
            button.image=menuBarSymbol(size:button.bounds.size,pinned:pinned)
            statusSymbolPinned=pinned
        }
        button.contentTintColor=nil
        // Dim without disabling the button: Settings and collection remain accessible.
        button.alphaValue=preferences.value.collectImages ? 1:0.45
        button.setAccessibilityValue(pinned ? label("Pin notes","固定便签") : "")
    }
    func updateMaterials(_ surfaces:[[String:Any]]) {
        guard let root=panel.contentView else{return}
        let allowed=Set(store.items.map{$0.id})
        var live=Set<String>()
        cardHitAreas.removeAll(keepingCapacity:true)
        for surface in surfaces.prefix(12) {
            guard let id=surface["id"] as? String,
                  allowed.contains(id)
                  || (id=="__preview" && previewing)
                  || (id=="__composer" && composing)
                  || ((id=="__compose-trigger" || id=="__empty-wrap") && expanded),
                  let x=surface["x"] as? Double,let y=surface["y"] as? Double,
                  let width=surface["width"] as? Double,let height=surface["height"] as? Double,
                  let angle=surface["angle"] as? Double,let opacity=surface["opacity"] as? Double,
                  [x,y,width,height,angle,opacity].allSatisfy({$0.isFinite}),width>0,width<=min(800,panel.frame.width),height>0,height<=panel.frame.height else{continue}
            if opacity>0.01 {cardHitAreas.append((center:NSPoint(x:x,y:y),size:NSSize(width:width,height:height),angle:angle * .pi/180))}
            guard allowed.contains(id),appearance != "paper" else{continue}
            live.insert(id)
            let material=materialViews[id] ?? NSVisualEffectView()
            if materialViews[id]==nil {
                material.material = .hudWindow;material.blendingMode = .behindWindow;material.state = .active
                material.wantsLayer=true;material.layer?.masksToBounds=true;material.maskImage=roundedMask(radius:12)
                root.addSubview(material,positioned:.below,relativeTo:web);materialViews[id]=material
            }
            material.appearance=NSAppearance(named:appearance=="graphite" ? .darkAqua:.aqua)
            material.frameCenterRotation=0
            material.frame=NSRect(x:x-width/2,y:root.bounds.height-y-height/2,width:width,height:height)
            material.frameCenterRotation = CGFloat(-angle);material.layer?.cornerRadius=12*CGFloat(width/(store.items.first(where:{$0.id==id})?.kind=="text" ? 150:160))
            material.alphaValue=CGFloat(min(1,max(0,opacity)))
        }
        for id in Array(materialViews.keys) where !live.contains(id) {materialViews.removeValue(forKey:id)?.removeFromSuperview()}
        updatePointerHitTest()
    }
    @objc func toggleTray() {
        if trayPanel != nil {closeTray();return}
        guard let button=status?.button,let window=button.window else{return}
        dismiss?.invalidate();cancelArming()
        let anchor=window.convertToScreen(button.convert(button.bounds,to:nil))
        let screen=window.screen ?? activeScreen,size=NSSize(width:232,height:126)
        let popup=NotePanel(contentRect:NSRect(x:min(max(anchor.maxX-size.width,screen.visibleFrame.minX+6),screen.visibleFrame.maxX-size.width-6),y:anchor.minY-size.height-4,width:size.width,height:size.height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        popup.keyboardAccess=true;popup.acceptsMouseMovedEvents=true;popup.level = .popUpMenu;popup.backgroundColor = .clear;popup.isOpaque=false;popup.hasShadow=true;popup.hidesOnDeactivate=false;popup.isReleasedWhenClosed=false
        trayPanel=popup;trayWeb=makeWebView(mode:"tray")
        let material=NSVisualEffectView(frame:NSRect(origin:.zero,size:size));material.material = .popover;material.blendingMode = .behindWindow;material.state = .active
        material.appearance=NSAppearance(named:.aqua);material.wantsLayer=true;material.layer?.cornerRadius=12;material.layer?.masksToBounds=true;material.maskImage=roundedMask(radius:12)
        trayWeb!.frame=material.bounds;trayWeb!.autoresizingMask=[.width,.height]
        trayWeb!.wantsLayer=true;trayWeb!.layer?.cornerRadius=12;trayWeb!.layer?.masksToBounds=true
        material.addSubview(trayWeb!)
        popup.contentView=material;popup.orderFrontRegardless()
    }
    func updateTrayPointer(at screenPoint:NSPoint=NSEvent.mouseLocation) {
        guard let trayPanel,let view=trayWeb else{return}
        let point=view.convert(trayPanel.convertPoint(fromScreen:screenPoint),from:nil)
        view.onPointerMoved?(view.bounds.contains(point) ? point:nil)
    }
    func closeTray() {
        if let view=trayWeb {readyViews.remove(ObjectIdentifier(view));sentItems.removeValue(forKey:ObjectIdentifier(view));view.configuration.userContentController.removeScriptMessageHandler(forName:"snapslot")}
        trayPanel?.orderOut(nil);trayPanel=nil;trayWeb=nil
    }
    @objc func togglePinned() {if pinned {collapse()}else{pinNotes()}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {if settings != nil {presentSettings()}else{reveal(focus:true)};return false}
    @objc func toggleImageIntake(){var next=preferences.value;next.collectImages.toggle();do{try savePreferences(next)}catch{self.error(error)}}
    @objc func openPreferences(){closeTray();openSettings(mode:"preferences")}
    @objc func selectedText(){collectSelectedText()}
    @objc func showNotes(){reveal(focus:true)}
    @objc func quit(){NSApp.terminate(nil)}
    func seed(){
        let image=NSImage(size:NSSize(width:480,height:300));image.lockFocus();NSColor(calibratedRed:0.5,green:0.72,blue:0.8,alpha:1).setFill();NSBezierPath(rect:NSRect(x:0,y:0,width:480,height:300)).fill();NSColor(calibratedRed:0.15,green:0.4,blue:0.4,alpha:1).setFill();let path=NSBezierPath();path.move(to:.zero);path.line(to:NSPoint(x:200,y:260));path.line(to:NSPoint(x:480,y:0));path.close();path.fill();image.unlockFocus()
        let sample=argument("--smoke-image").flatMap {NSImage(contentsOfFile:$0)} ?? image
        _ = try? store.addPNG(imagePNG(sample),title:"海边的小城.png",display:displayID(activeScreen));_ = try? store.addText("A little idea\nKeep useful things close.\nTake a breath.",display:displayID(activeScreen))
    }
    func snapshot(_ view:WKWebView,to url:URL) async throws {
        let image:NSImage=try await withCheckedThrowingContinuation{ continuation in
            view.takeSnapshot(with:nil){image,error in
                if let error {continuation.resume(throwing:error)}
                else if let image {continuation.resume(returning:image)}
                else {continuation.resume(throwing:StoreError.invalidImage)}
            }
        }
        try imagePNG(image).write(to:url)
    }
    func checkStatusIcon() {
        smokeStarted=true
        guard let output=argument("--status-icon-check"),let button=status?.button else{return}
        Task { @MainActor in
            do {
                let directory=URL(fileURLWithPath:output,isDirectory:true)
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
                var checks:[String]=[]
                func check(_ condition:Bool,_ description:String) throws {
                    guard condition else{throw StoreError.invalidConfiguration(description)}
                    checks.append("PASS: "+description)
                }
                let originalPreferences=preferences.value,clipboardCount=NSPasteboard.general.changeCount
                let originalAppearance=button.appearance
                // Compare with an untinted standard status item in the same menu bar.
                let reference=NSStatusBar.system.statusItem(withLength:28)
                defer {NSStatusBar.system.removeStatusItem(reference)}
                reference.button?.image=NSImage(systemSymbolName:"square.fill",accessibilityDescription:nil)
                @MainActor func bitmap(_ view:NSView) throws -> NSBitmapImageRep {
                    guard let result=view.bitmapImageRepForCachingDisplay(in:view.bounds) else{throw StoreError.invalidImage}
                    view.cacheDisplay(in:view.bounds,to:result);return result
                }
                func brightestInk(_ image:NSBitmapImageRep) -> CGFloat {
                    var value:CGFloat=0
                    for y in 0..<image.pixelsHigh {for x in 0..<image.pixelsWide {
                        guard let colour=image.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB),colour.alphaComponent>0.9 else{continue}
                        value=max(value,(colour.redComponent+colour.greenComponent+colour.blueComponent)/3)
                    }}
                    return value
                }
                for (name,appearance) in [("light",NSAppearance.Name.aqua),("dark",NSAppearance.Name.darkAqua)] {
                    button.appearance=NSAppearance(named:appearance);reference.button?.appearance=button.appearance
                    for collect in [true,false] {for pin in [false,true] {
                        var next=preferences.value;next.collectImages=collect;try preferences.save(next)
                        pinned=pin;updateStatusIndicator()
                        reference.button?.alphaValue=button.alphaValue
                        try await Task.sleep(nanoseconds:80_000_000)
                        let frame=try bitmap(button)
                        let expected=try bitmap(reference.button!)
                        try check(button.image?.isTemplate==true && button.contentTintColor==nil,"\(name), collection \(collect), pinned \(pin): AppKit owns symbol and dot tint")
                        try check(button.imageScaling == .scaleNone && button.image?.size==button.bounds.size,"\(name), collection \(collect), pinned \(pin): the 17 by 15 pt symbol is not shrunk by the full-button mask")
                        try check(button.isEnabled && button.alphaValue==(collect ? 1:0.45),"\(name), collection \(collect), pinned \(pin): collection dims without disabling menu actions")
                        try check(abs(brightestInk(frame)-brightestInk(expected))<0.08,"\(name), collection \(collect), pinned \(pin): rendered symbol matches a standard untinted status item")
                        guard let data=frame.representation(using:.png,properties:[:]) else{throw StoreError.invalidImage}
                        try data.write(to:directory.appendingPathComponent("\(name)-\(collect ? "on":"off")-\(pin ? "pinned":"unpinned").png"))
                    }}
                }
                let size=button.bounds.size
                let without=NSBitmapImageRep(data:menuBarSymbol(size:size,pinned:false).tiffRepresentation!)!
                let with=NSBitmapImageRep(data:menuBarSymbol(size:size,pinned:true).tiffRepresentation!)!
                var extra=0,escaped=false
                for y in 0..<with.pixelsHigh {for x in 0..<with.pixelsWide {
                    let delta=with.colorAt(x:x,y:y)!.alphaComponent-without.colorAt(x:x,y:y)!.alphaComponent
                    if delta>0.01 {
                        extra+=1
                        let px=(CGFloat(x)+0.5)*size.width/CGFloat(with.pixelsWide)
                        let py=(CGFloat(y)+0.5)*size.height/CGFloat(with.pixelsHigh)
                        if px<size.width-4.5 || px>size.width-0.5 || py<size.height-3.5 {escaped=true}
                    }
                }}
                try check(extra>0 && !escaped,"Pinning changes only the bottom-right 3 px marker in the shared alpha mask")
                try check(NSPasteboard.general.changeCount==clipboardCount,"Status appearance checks leave the user's clipboard unchanged")
                button.appearance=originalAppearance;pinned=false;try preferences.save(originalPreferences);updateStatusIndicator()
                try (checks.joined(separator:"\n")+"\n").write(to:directory.appendingPathComponent("checks.txt"),atomically:true,encoding:.utf8)
                print("Status icon checks passed: \(checks.count)");fflush(stdout);NSApp.terminate(nil)
            }catch{fatal(error)}
        }
    }
    func checkDockMenu() {
        smokeStarted=true
        guard let output=argument("--dock-menu-check") else{return}
        Task { @MainActor in
            do {
                let directory=URL(fileURLWithPath:output,isDirectory:true)
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
                var checks:[String]=[]
                func check(_ value:Bool,_ message:String) throws {
                    guard value else{throw StoreError.invalidConfiguration(message)};checks.append("PASS: "+message)
                }
                @MainActor func dock() throws -> NSMenu {
                    guard let menu=applicationDockMenu(NSApp) else{throw StoreError.invalidConfiguration("No Dock menu")};return menu
                }
                @MainActor func index(_ action:Selector,in menu:NSMenu) throws -> Int {
                    guard let index=menu.items.firstIndex(where:{$0.action==action}) else{throw StoreError.invalidConfiguration("Missing Dock action")};return index
                }
                let originalLocale=locale,originalPreferences=preferences.value
                for language in locales {
                    locale=language;let menu=try dock()
                    try check(menu.items.filter{!$0.isSeparatorItem}.count==4,"Dock exposes four custom actions in \(language)")
                    try check(menu.items.contains{$0.title==label("Show notes","展开便签")} && menu.items.contains{$0.title==label("Settings","设置")+"…"},"Dock labels follow \(language)")
                }
                locale=originalLocale
                var menu=try dock()
                try check(!menu.items.contains{$0.action == #selector(quit)},"System Dock Quit is not duplicated")
                try check(menu.items.filter{!$0.isSeparatorItem}.allSatisfy{($0.target as AnyObject?) === self},"Dock actions route to the existing app controller")
                menu.performActionForItem(at:try index(#selector(togglePinned),in:menu))
                try check(pinned && expanded && statusSymbolPinned==true,"Dock Pin opens and fixes notes using the existing pin action")
                menu=try dock()
                try check(menu.items[try index(#selector(togglePinned),in:menu)].state == .on,"A fresh Dock menu reflects pinned state")
                menu.performActionForItem(at:try index(#selector(togglePinned),in:menu))
                try check(!pinned && !expanded && statusSymbolPinned==false,"Dock Unpin collapses notes and removes the status marker")
                menu=try dock();let intakeBefore=preferences.value.collectImages
                let globalClipboard=NSPasteboard.general.changeCount
                menu.performActionForItem(at:try index(#selector(toggleImageIntake),in:menu))
                try check(preferences.value.collectImages != intakeBefore,"Dock image collection toggles the real preference")
                menu=try dock()
                try check(menu.items[try index(#selector(toggleImageIntake),in:menu)].state == (preferences.value.collectImages ? .on:.off),"Dock image collection checkmark uses live state")
                try check(NSPasteboard.general.changeCount==globalClipboard,"Dock checks leave the user's general clipboard untouched")
                menu.performActionForItem(at:try index(#selector(showNotes),in:menu))
                try check(expanded && !pinned,"Dock Show notes reveals without changing pinning")
                menu.performActionForItem(at:try index(#selector(openPreferences),in:menu))
                for _ in 0..<50 {if let settingsWeb,readyViews.contains(ObjectIdentifier(settingsWeb)){break};try await Task.sleep(nanoseconds:100_000_000)}
                try check(settings != nil && settings!.isVisible && settingsWeb != nil,"Dock Settings opens the actual native settings window")
                let originalWindow=settings!;originalWindow.miniaturize(nil)
                try await Task.sleep(nanoseconds:500_000_000)
                menu=try dock();menu.performActionForItem(at:try index(#selector(openPreferences),in:menu))
                for _ in 0..<30 {if !originalWindow.isMiniaturized && originalWindow.isVisible {break};try await Task.sleep(nanoseconds:100_000_000)}
                try check(settings===originalWindow && !originalWindow.isMiniaturized && originalWindow.isVisible,"Dock Settings restores the same minimized window")
                try preferences.save(originalPreferences);closeSettings()
                try (checks.joined(separator:"\n")+"\n").write(to:directory.appendingPathComponent("checks.txt"),atomically:true,encoding:.utf8)
                print("Dock menu checks passed: \(checks.count)");fflush(stdout);NSApp.terminate(nil)
            }catch{fatal(error)}
        }
    }
    func smoke(){
        smokeStarted=true
        guard let output=argument("--smoke-test") else{return}
        Task { @MainActor in
            do {
                let directory=URL(fileURLWithPath:output,isDirectory:true);try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
                dismissalPointer = { NSPoint(x:self.activeScreen.frame.midX,y:self.activeScreen.visibleFrame.maxY-100) }
                dismissalButtons={0}
                var checks:[String]=[]
                func check(_ condition:Bool,_ description:String) throws {guard condition else{throw NSError(domain:"SnapSlot.Smoke",code:1,userInfo:[NSLocalizedDescriptionKey:description])};checks.append("PASS: "+description)}
                @MainActor func waitForSettings() async throws -> NativeWebView {
                    for _ in 0..<50 {if let view=self.settingsWeb,self.readyViews.contains(ObjectIdentifier(view)){return view};try await Task.sleep(nanoseconds:100_000_000)}
                    throw StoreError.invalidConfiguration("Settings did not initialize")
                }
                @MainActor func snapshotStatus(_ name:String) throws {
                    guard let button=status?.button,let bitmap=button.bitmapImageRepForCachingDisplay(in:button.bounds) else{throw StoreError.invalidConfiguration("Menu-bar snapshot failed")}
                    button.cacheDisplay(in:button.bounds,to:bitmap)
                    guard let data=bitmap.representation(using:.png,properties:[:]) else{throw StoreError.invalidImage}
                    try data.write(to:directory.appendingPathComponent(name))
                }
                try await snapshot(web,to:directory.appendingPathComponent("macos-notes-mixed.png"))
                try check(!panel.isKeyWindow,"Pointer reveal does not activate the note panel")
                try check(status?.isVisible==true && status?.button?.image != nil && status?.button?.window?.isVisible==true,"Menu-bar icon is visible from startup before opening notes or settings")
                try snapshotStatus("macos-status-unpinned.png")
                let sourceIcon=Bundle.main.url(forResource:"BrandIcon",withExtension:"png")
                try check(sourceIcon != nil && brandIcon() != nil && NSApp.applicationIconImage != nil,"Dock and menu-bar icons load the bundled current brand asset")
                let imageItem=store.items[0],textItem=store.items[1]
                let rectangle=try await web.evaluateJavaScript("(()=>{const r=document.querySelector('[data-note]').getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()") as! [String:Double]
                let clipboard=NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke")),clipboardBefore=clipboard.changeCount
                let viewPoint=NSPoint(x:rectangle["x"]!,y:web.isFlipped ? rectangle["y"]!:web.bounds.height-rectangle["y"]!)
                let windowPoint=web.convert(viewPoint,to:nil)
                updatePointerFeedback(at:panel.convertPoint(toScreen:windowPoint))
                try await Task.sleep(nanoseconds:300_000_000)
                let highlighted=try await web.evaluateJavaScript("!!document.querySelector('[data-arm].host-hover') && getComputedStyle(document.querySelector('[data-arm].host-hover button:last-child')).opacity==='1'") as? Bool
                try check(highlighted==true && clipboard.changeCount==clipboardBefore,"Inactive-host hover reveals the website remove button without copying")
                updatePointerHitTest(at:panel.convertPoint(toScreen:windowPoint))
                let cardReceivesClicks = !panel.ignoresMouseEvents
                updatePointerHitTest(at:panel.convertPoint(toScreen:NSPoint(x:10,y:10)))
                try check(cardReceivesClicks && panel.ignoresMouseEvents,"Fan cards receive clicks while transparent space passes through to other apps")
                updatePointerHitTest(at:panel.convertPoint(toScreen:windowPoint))
                try check(web.acceptsFirstMouse(for:nil) && panel.acceptsMouseMovedEvents,"Native note view accepts the first click and mouse movement")
                for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                    let event=NSEvent.mouseEvent(with:type,location:windowPoint,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:type == .leftMouseDown ? 1:0)!
                    panel.sendEvent(event);try await Task.sleep(nanoseconds:100_000_000)
                }
                try check(clipboard.data(forType:.png)==Data(contentsOf:imageItem.fileURL),"First native click copies the original image without an activation click")
                try copy(textItem);try check(clipboard.string(forType:.string)==textItem.text,"Native text clipboard preserves the full payload")
                checks += try await checkClipboardIntake(sample:Data(contentsOf:imageItem.fileURL))
                store.remove(id:imageItem.id)
                try check(FileManager.default.fileExists(atPath:imageItem.fileURL.path),"Removed exports survive for existing file drag consumers")
                try store.addPNG(Data(contentsOf:imageItem.fileURL),title:"Arrival regression",display:displayID(activeScreen))
                let arrivalID=String(data:try JSONEncoder().encode(store.items.last!.id),encoding:.utf8)!
                _ = try await web.evaluateJavaScript("""
                    window.arrivalProbe={id:\(arrivalID),starts:[],opacity:[],started:null,done:false,reduced:false};
                    window.arrivalListener=e=>{
                        const card=document.querySelector('[data-arm="'+window.arrivalProbe.id+'"] > div');
                        if(e.target===card)window.arrivalProbe.starts.push(e.animationName);
                    };
                    document.addEventListener('animationstart',window.arrivalListener);
                    function sampleArrival(){
                        const probe=window.arrivalProbe,card=document.querySelector('[data-arm="'+probe.id+'"] > div');
                        if(card){
                            const style=getComputedStyle(card);
                            if(probe.started===null){probe.started=performance.now();probe.reduced=style.animationName==='none';}
                            const elapsed=performance.now()-probe.started;
                            if(elapsed>900)probe.opacity.push(Number(style.opacity));
                            if(elapsed>=2050){
                                probe.done=true;probe.freshExpired=style.getPropertyValue('--drop-distance').trim()!=='-64px';
                                document.removeEventListener('animationstart',window.arrivalListener);return;
                            }
                        }
                        requestAnimationFrame(sampleArrival);
                    }
                    requestAnimationFrame(sampleArrival);
                    """)
                state()
                // Start timing when this note actually renders, not when the host queues a message.
                for _ in 0..<80 {
                    if try await web.evaluateJavaScript("window.arrivalProbe.done") as? Bool == true {break}
                    try await Task.sleep(nanoseconds:100_000_000)
                }
                let arrivalResult=try await web.evaluateJavaScript("({done:window.arrivalProbe.done,starts:window.arrivalProbe.starts,samples:window.arrivalProbe.opacity.length,minOpacity:Math.min(1,...window.arrivalProbe.opacity),reduced:window.arrivalProbe.reduced,freshExpired:window.arrivalProbe.freshExpired===true})") as! [String:Any]
                let starts=arrivalResult["starts"] as? [String] ?? [],reduced=arrivalResult["reduced"] as? Bool == true
                let stableArrival=arrivalResult["done"] as? Bool == true && starts.count==(reduced ? 0:1) && (arrivalResult["samples"] as? Int ?? 0)>0 && (arrivalResult["minOpacity"] as? Double ?? 0)>0.99 && arrivalResult["freshExpired"] as? Bool == true
                print("CHECK: arrival animation \(arrivalResult)");fflush(stdout)
                try check(stableArrival,"A new image animates once (or respects reduced motion) and stays opaque when its fresh marker expires in real WKWebView")
                for i in 0..<35 {try store.addText("Note \(i)\nKeep useful things close.",display:displayID(activeScreen))};state()
                try await Task.sleep(nanoseconds:900_000_000)
                let geometry=try await web.evaluateJavaScript("(()=>{const face=document.querySelector('[data-focus=true]'),arm=face.closest('[data-arm]'),style=getComputedStyle(face);return {count:document.querySelectorAll('[data-arm]').length,width:face.offsetWidth,height:face.offsetHeight,radius:style.borderRadius,origin:getComputedStyle(arm).transformOrigin}})()") as! [String:Any]
                try check(store.items.count==30 && geometry["count"] as? Int==30,"Native session and rendered fan enforce the website's 30-note capacity")
                try check(geometry["width"] as? Int==150 && geometry["height"] as? Int==116 && geometry["radius"] as? String=="12px","Native text-card geometry matches the website at 150×116 with a 12px edge; observed \(geometry)")
                let unclipped=try await web.evaluateJavaScript("Array.from(document.querySelectorAll('[data-arm][aria-hidden=false]')).every(arm=>arm.querySelector('[data-note]').getBoundingClientRect().bottom<innerHeight-20)") as? Bool
                try check(unclipped==true,"Native transparent window does not crop the fan's outer cards or shadows")
                try check(!materialViews.isEmpty,"AppKit supplies behind-window blur only underneath visible fan cards")
                updatePointerFeedback(at:NSPoint(x:-1000,y:-1000))
                try await snapshot(web,to:directory.appendingPathComponent("macos-notes-glass.png"))
                openSettings(mode:"preferences");let settingsView=try await waitForSettings()
                try await Task.sleep(nanoseconds:350_000_000)
                #if APP_STORE
                let updateRequirement="!document.querySelector('[data-update-row]')"
                #else
                let updateRequirement="!!document.querySelector('[data-update-row]')"
                #endif
                let controls=try await settingsView.evaluateJavaScript("document.querySelectorAll('[role=switch]').length===4 && document.querySelectorAll('[data-swatch]').length===3 && document.querySelectorAll('select option').length===6 && ("+updateRequirement+")") as? Bool
                try check(controls==true && settings!.frame.width==420,"Settings expose four macOS switches, three appearances, six languages and distribution-appropriate updates")
                try check(settings!.level.rawValue>panel.level.rawValue,"Foreground Settings stays above the pinned note panel")
                try check(settingsView.layer?.masksToBounds==true && (settings!.contentView as? NSVisualEffectView)?.maskImage != nil,"Settings clips both web content and native material to the rounded window")
                let originalSettings=settings!
                _ = try await settingsView.evaluateJavaScript("document.querySelectorAll('header button')[1].click()")
                try await Task.sleep(nanoseconds:500_000_000)
                try check(originalSettings.isMiniaturized,"The settings minimize button minimizes its real AppKit window")
                openPreferences()
                for _ in 0..<30 {if !originalSettings.isMiniaturized && originalSettings.isVisible && originalSettings.isKeyWindow && NSApp.isActive {break};try await Task.sleep(nanoseconds:100_000_000)}
                try check(settings===originalSettings && !originalSettings.isMiniaturized && originalSettings.isVisible && originalSettings.isKeyWindow && NSApp.isActive,"Opening Settings from the status menu restores the same minimized window to the foreground")
                do {
                    let saved=preferences.value,competitor=HotKeys()
                    let occupied=AppPreferences(textShortcut:Shortcut(key:"F7",shift:true,meta:true),openShortcut:Shortcut(key:"F5",shift:true,meta:true))
                    try competitor.apply(occupied);try preferences.save(occupied);hotkeys=HotKeys()
                    defer{hotkeys=nil;try? preferences.save(saved);shortcutChanges=[];sendPreferences(to:settingsView)}
                    openPreferences();try await Task.sleep(nanoseconds:250_000_000)
                    let warnings=try await settingsView.evaluateJavaScript("document.querySelectorAll('.native-shortcut-warning').length===2 && !document.querySelector('.native-shortcut[aria-pressed=true]')") as? Bool
                    try check(shortcutChanges.count==2 && warnings==true,"Opening Settings detects and displays both occupied shortcuts before editing either action")
                }
                dismissalPointer = { NSPoint(x:self.activeScreen.frame.midX,y:self.activeScreen.visibleFrame.maxY-400) }
                for phase in ["foreground","background","minimized"] {
                    pinned=false;peekUntil = .distantPast
                    if phase=="foreground" {presentSettings();reveal(focus:false)}
                    if phase=="background" {reveal(focus:true)}
                    if phase=="minimized" {originalSettings.miniaturize(nil);reveal(focus:false)}
                    scheduleDismiss();try await Task.sleep(nanoseconds:750_000_000)
                    try check(!expanded && settings===originalSettings,"Unpinned notes dismiss with Settings \(phase) and leave Settings available")
                }
                presentSettings();reveal(focus:false);pinned=true;scheduleDismiss()
                try await Task.sleep(nanoseconds:650_000_000)
                try check(expanded && pinned,"Pinned notes remain visible when the pointer leaves with Settings open")
                pinned=false;dismissalPointer = { NSPoint(x:self.activeScreen.frame.midX,y:self.activeScreen.visibleFrame.maxY-100) };reveal(focus:false);state()
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[data-shortcut-row=text] button').click()")
                try await Task.sleep(nanoseconds:150_000_000)
                try check(recordingShortcut,"The text shortcut row starts native shortcut recording")
                try check(shortcutRecording.active && GetSymbolicHotKeyMode()==0,"Foreground recording leaves other applications and system hotkeys enabled")
                _ = try await settingsView.evaluateJavaScript("dispatchEvent(new KeyboardEvent('keydown',{code:'KeyY',key:'Y',ctrlKey:true,altKey:true,shiftKey:true,bubbles:true}));dispatchEvent(new KeyboardEvent('keyup',{code:'KeyY',key:'Y',ctrlKey:true,altKey:true,shiftKey:true,bubbles:true}))")
                try await Task.sleep(nanoseconds:250_000_000)
                try check(!recordingShortcut && preferences.value.textShortcut==Shortcut(key:"KeyY",shift:true),"Recording a text shortcut persists the actual combination after key release")
                try check(!shortcutRecording.active && GetSymbolicHotKeyMode()==0,"Committing a shortcut ends recording while other applications hotkeys stay enabled")
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[data-shortcut-row=open] button').click()")
                try await Task.sleep(nanoseconds:100_000_000)
                _ = try await settingsView.evaluateJavaScript("dispatchEvent(new KeyboardEvent('keydown',{code:'KeyO',key:'O',ctrlKey:true,altKey:true,shiftKey:true,bubbles:true}));dispatchEvent(new KeyboardEvent('keyup',{code:'KeyO',key:'O',ctrlKey:true,altKey:true,shiftKey:true,bubbles:true}))")
                try await Task.sleep(nanoseconds:250_000_000)
                try check(preferences.value.openShortcut==Shortcut(key:"KeyO",shift:true),"The opening shortcut is editable and persisted independently of the text shortcut")
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[role=switch]').click()")
                try await Task.sleep(nanoseconds:250_000_000)
                try check(!preferences.value.collectImages && PreferencesStore(url:preferences.url).value==preferences.value,"Website intake switch immediately updates and persists native preferences")
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[data-swatch=paper]').click()")
                try await Task.sleep(nanoseconds:500_000_000)
                let paper=try await web.evaluateJavaScript("getComputedStyle(document.querySelector('[data-focus=true]')).backgroundColor") as? String
                try check(appearance=="paper" && paper=="rgb(255, 255, 255)" && materialViews.isEmpty,"White paper preset synchronizes settings and fan and disables native blur")
                try await snapshot(web,to:directory.appendingPathComponent("macos-notes-paper.png"))
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[data-swatch=graphite]').click()")
                try await Task.sleep(nanoseconds:500_000_000)
                let graphite=try await web.evaluateJavaScript("getComputedStyle(document.querySelector('[data-focus=true]')).color") as? String
                try check(appearance=="graphite" && graphite=="rgb(245, 244, 252)","Graphite preset uses a dark navy material and light text")
                try await snapshot(web,to:directory.appendingPathComponent("macos-notes-graphite.png"))
                _ = try await settingsView.evaluateJavaScript("document.querySelector('[data-swatch=glass]').click();const select=document.querySelector('select');select.value='zh-Hans';select.dispatchEvent(new Event('change',{bubbles:true}))")
                try await Task.sleep(nanoseconds:350_000_000)
                try check(locale=="zh-Hans","Website language selector changes the native locale immediately")
                shortcutChanges=[ShortcutChange(target:.text,requested:Shortcut(key:"KeyT"),replacement:preferences.value.textShortcut),ShortcutChange(target:.open,requested:.open,replacement:preferences.value.openShortcut)]
                sendPreferences(to:settingsView);try await Task.sleep(nanoseconds:250_000_000)
                let conflictRows=try await settingsView.evaluateJavaScript("Array.from(document.querySelectorAll('.native-shortcut-hint')).filter(row=>row.textContent.includes('被占用，已修改为')).length===2") as? Bool
                try check(conflictRows==true,"Both shortcut rows show the occupied combination, actual replacement and a way to edit it")
                let lastControlMetrics=try await settingsView.evaluateJavaScript("(()=>{const b=Array.from(document.querySelectorAll('.native-window button')).at(-1),body=document.querySelector('.native-window > div');return {bottom:b?Math.ceil(b.getBoundingClientRect().bottom):0,innerHeight,scrollable:!!body&&body.scrollHeight>body.clientHeight}})()") as! [String:Any]
                let lastBottom=lastControlMetrics["bottom"] as? Double ?? 9999
                let viewHeight=lastControlMetrics["innerHeight"] as? Double ?? 0
                let scrollable=lastControlMetrics["scrollable"] as? Bool ?? false
                let screenCap=(settings!.screen?.visibleFrame ?? activeScreen.visibleFrame).height-24
                try check(settings!.frame.height>442 && (lastBottom<=viewHeight+1 || (settings!.frame.height>=screenCap-2 && scrollable)),"Settings grows to fit conflict explanations without hiding the last control; frameHeight=\(settings!.frame.height), lastBottom=\(lastBottom), innerHeight=\(viewHeight), screenCap=\(screenCap)")
                try await snapshot(settingsView,to:directory.appendingPathComponent("macos-shortcut-conflicts.png"))
                try savePreferences(preferences.value,editing:.text)
                try check(shortcutChanges.count==1 && shortcutChanges[0].target == .open,"A deliberate shortcut change clears only that action's conflict explanation")
                _ = try await settingsView.evaluateJavaScript("document.querySelectorAll('[role=switch]')[1].click()")
                try await Task.sleep(nanoseconds:150_000_000)
                try check(pinned && expanded,"Settings pin switch opens and pins the fan")
                let button=status!.button!
                try check(statusSymbolPinned==true && button.image?.isTemplate==true && button.contentTintColor==nil && button.image?.size==button.bounds.size,"Pinning adds the bottom-right 3 px dot to the same system-tinted template without adding a hit target")
                try snapshotStatus("macos-status-pinned.png")
                _ = try await settingsView.evaluateJavaScript("document.querySelectorAll('[role=switch]')[1].click()")
                try await Task.sleep(nanoseconds:150_000_000)
                try check(!pinned && statusSymbolPinned==false,"Unpinning immediately removes the menu-bar dot")
                _ = try await settingsView.evaluateJavaScript("document.querySelectorAll('[role=switch]')[1].click()")
                try await Task.sleep(nanoseconds:150_000_000)
                pinSelection("全选或者选中这段文字\nFull selected payload 📝")
                try check(pinned && clipboard.string(forType:.string)==store.items.last?.text,"New selected text keeps the pinned fan open and copies the full payload")
                try await snapshot(settingsView,to:directory.appendingPathComponent("macos-settings.png"))
                closeSettings();try check(pinned,"Closing settings preserves the user's pinned state")
                setupMenu();try await Task.sleep(nanoseconds:250_000_000);toggleTray()
                for _ in 0..<50 {if let view=trayWeb,readyViews.contains(ObjectIdentifier(view)){break};try await Task.sleep(nanoseconds:100_000_000)}
                if let trayWeb {
                    try await Task.sleep(nanoseconds:350_000_000)
                    let menu=try await trayWeb.evaluateJavaScript("document.querySelectorAll('[role=menuitem]').length===2 && document.querySelectorAll('[role=menuitemcheckbox]').length===2") as? Bool
                    try check(menu==true,"Real menu-bar popup matches the website's four-row menu with Quit")
                    let painted=try await trayWeb.evaluateJavaScript("(()=>{const menu=document.querySelector('[role=menu]');return menu.getBoundingClientRect().width>200 && Number(getComputedStyle(menu).opacity)>.99})()") as? Bool
                    try check(painted==true && trayPanel!.frame.intersects(activeScreen.frame),"Menu-bar popup is on screen and finishes its opening animation")
                    let rows=try await trayWeb.evaluateJavaScript("Array.from(document.querySelectorAll('.native-menu button')).map(button=>{const r=button.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})") as! [[String:Double]]
                    var highlighted=true
                    for (index,row) in rows.enumerated() {
                        let local=NSPoint(x:row["x"]!,y:trayWeb.isFlipped ? row["y"]!:trayWeb.bounds.height-row["y"]!)
                        let point=trayWeb.convert(local,to:nil)
                        let event=NSEvent.mouseEvent(with:.mouseMoved,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:trayPanel!.windowNumber,context:nil,eventNumber:index,clickCount:0,pressure:0)!
                        trayWeb.mouseMoved(with:event)
                        try await Task.sleep(nanoseconds:80_000_000)
                        let selected=try await trayWeb.evaluateJavaScript("(()=>{const rows=document.querySelectorAll('.native-menu button'),row=rows[\(index)],style=getComputedStyle(row);return document.querySelectorAll('.native-menu .host-hover').length===1 && row.classList.contains('host-hover') && style.backgroundColor==='rgba(166, 240, 34, 0.14)' && style.color==='rgb(166, 240, 34)' && getComputedStyle(row.firstElementChild).color===style.color})()") as? Bool
                        highlighted = highlighted && selected==true
                    }
                    try check(highlighted && trayPanel!.acceptsMouseMovedEvents && trayWeb.trackingAreas.contains{$0.options.contains(.activeAlways)},"All four inactive menu rows use the RimNote lime selection surface and readable text and checkmarks")
                    try await snapshot(trayWeb,to:directory.appendingPathComponent("macos-menu.png"))
                    trayWeb.onPointerMoved?(nil);try await Task.sleep(nanoseconds:80_000_000)
                    let cleared=try await trayWeb.evaluateJavaScript("document.querySelectorAll('.native-menu .host-hover').length===0") as? Bool
                    try check(cleared==true,"Menu hover selection clears when the pointer leaves the popup")
                }else{throw StoreError.invalidText}
                closeTray();collapse()
                dismissalPointer = { NSPoint(x:self.activeScreen.frame.midX,y:self.activeScreen.visibleFrame.minY+10) }
                pinSelection("Selected payload 📝\nSame desktop behavior")
                try check(expanded && !pinned,"New selected text peeks without fixing the fan")
                try check(peekUntil.timeIntervalSinceNow<=4.1,"Arrival peek is configured for four seconds")
                for _ in 0..<65 {if !expanded {break};try await Task.sleep(nanoseconds:100_000_000)}
                try check(!expanded && !pinned,"Collected notes collapse after the four-second peek when the pointer is outside; expanded=\(expanded), pinned=\(pinned), previewing=\(previewing), dragging=\(dragging), timer=\(dismiss?.isValid ?? false)")
                // The next scenario selects text inside the note. Stop simulating
                // a pointer outside the rail, which would dismiss it mid-selection.
                dismissalPointer = { NSPoint(x:self.activeScreen.frame.midX,y:self.activeScreen.visibleFrame.maxY-100) }
                reveal(focus:false)
                try await Task.sleep(nanoseconds:350_000_000)
                _ = try await web.evaluateJavaScript("document.querySelector('[data-focus=true]').dispatchEvent(new KeyboardEvent('keydown',{key:' ',code:'Space',bubbles:true}))")
                try await Task.sleep(nanoseconds:350_000_000)
                let previewOpen=try await web.evaluateJavaScript("!!document.querySelector('[data-native-region=__preview]') && document.querySelector('[data-native-region=__preview]').textContent.includes('Selected payload')") as? Bool
                try check(previewing && !pinned && panel.frame.height>360 && previewOpen==true,"Space opens the full note in a larger native reading surface without pinning")
                try await snapshot(web,to:directory.appendingPathComponent("macos-note-preview.png"))
                _ = try await web.evaluateJavaScript("dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}))")
                try await Task.sleep(nanoseconds:250_000_000)
                try check(!previewing && expanded && !pinned && panel.frame.height==360,"Escape closes only the reading surface and restores the unpinned fan")
                _ = try await web.evaluateJavaScript("const r=document.createRange();r.selectNodeContents(document.querySelector('[data-focus=true] [data-note-text]'));const selection=getSelection();selection.removeAllRanges();selection.addRange(r)")
                try await Task.sleep(nanoseconds:100_000_000)
                let selectedPayload=try await web.evaluateJavaScript("getSelection().toString().trim()") as? String ?? ""
                try check(!selectedPayload.isEmpty,"Selected note text remains available while the pointer is inside the fan")
                let chip=try await web.evaluateJavaScript("!!document.querySelector('.native-selection')") as? Bool
                try check(chip==false,"Selecting note text does not show a blocking floating chip")
                let previousSelectionID=store.items.last?.id
                let ts=preferences.value.textShortcut
                _ = try await web.evaluateJavaScript("dispatchEvent(new KeyboardEvent('keydown',{code:'\(ts.key)',key:'\(ts.key)',ctrlKey:\(ts.control),altKey:\(ts.alt),shiftKey:\(ts.shift),metaKey:\(ts.meta),bubbles:true}))")
                for _ in 0..<40 {
                    if store.items.last?.id != previousSelectionID && store.items.last?.text==selectedPayload && clipboard.string(forType:.string)==selectedPayload && !pinned {break}
                    try await Task.sleep(nanoseconds:50_000_000)
                }
                try check(store.items.last?.id != previousSelectionID && store.items.last?.text==selectedPayload && clipboard.string(forType:.string)==selectedPayload && !pinned,"Collecting selected note text creates a note and preserves its full payload, clipboard and unpinned state; selected characters=\(selectedPayload.count), new item=\(store.items.last?.id != previousSelectionID), clipboard matches=\(clipboard.string(forType:.string)==selectedPayload), pinned=\(pinned)")
                // Verify new v1.2+ native capabilities: hotkey toggle, quick note, edit, floating window, Vision OCR.
                toggleRailFromShortcut()
                try check(!expanded,"Pressing the open shortcut while expanded on the same screen collapses the fan")
                toggleRailFromShortcut()
                try check(expanded,"Pressing the open shortcut while collapsed reveals the fan")
                let beforeCreate=store.items.count
                let created=try store.addText("Quick scratch thought\nLine 2",display:"other-display")
                state();try await Task.sleep(nanoseconds:150_000_000)
                let visibleAcrossDisplays=try await web.evaluateJavaScript("!!document.querySelector('[data-arm=\"\(created.id)\"]')") as? Bool
                try check(visibleAcrossDisplays==true && created.fileURL.lastPathComponent.hasPrefix("Quick scratch thought"),"Notes are shared across displays and exported with human-readable filenames; count=\(beforeCreate)->\(store.items.count)")
                _ = try store.updateText(id:created.id,text:"Edited scratch thought")
                for key in Array(sentItems.keys) { sentItems[key]?.remove(created.id) }
                state();try await Task.sleep(nanoseconds:150_000_000)
                let editedVisible=try await web.evaluateJavaScript("document.querySelector('[data-arm=\"\(created.id)\"]')?.textContent?.includes('Edited scratch thought')===true") as? Bool
                try check(editedVisible==true && (try String(contentsOf:created.fileURL,encoding:.utf8))=="Edited scratch thought","Editing a text note updates both the rendered card and exported file")
                try openFloat(id:created.id)
                try await Task.sleep(nanoseconds:300_000_000)
                try check(floats[created.id]?.panel.isVisible==true,"A note can tear off into an independent floating sticky window")
                closeFloat(id:created.id)
                try check(floats[created.id]==nil,"Closing a floating window cleans it up without removing the session note")
                let ocrImage=NSImage(size:NSSize(width:320,height:100));ocrImage.lockFocus()
                NSColor.white.setFill();NSBezierPath(rect:NSRect(x:0,y:0,width:320,height:100)).fill()
                ("HELLO 2026" as NSString).draw(at:NSPoint(x:30,y:32),withAttributes:[.font:NSFont.boldSystemFont(ofSize:36),.foregroundColor:NSColor.black])
                ocrImage.unlockFocus()
                let ocrItem=try store.addPNG(try imagePNG(ocrImage),title:"OCR Test",display:displayID(activeScreen))
                let ocrText:String=try await withCheckedThrowingContinuation { continuation in
                    TextRecognition.recognize(fileURL:ocrItem.fileURL) { result in continuation.resume(with:result) }
                }
                try check(ocrText.uppercased().contains("HELLO") || ocrText.contains("2026"),"Local Vision OCR extracts text from an image note offline; recognized=\(ocrText)")
                // Verify real AppKit mouse click on the empty-state "+ Quick note" button opens the composer.
                store.clear();previews.removeAll();state();try await Task.sleep(nanoseconds:500_000_000)
                let addRect=try await web.evaluateJavaScript("(()=>{const r=document.querySelector('.native-empty-add').getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()") as! [String:Double]
                let addViewPoint=NSPoint(x:addRect["x"]!,y:web.isFlipped ? addRect["y"]!:web.bounds.height-addRect["y"]!)
                let addWindowPoint=web.convert(addViewPoint,to:nil)
                updatePointerHitTest(at:panel.convertPoint(toScreen:addWindowPoint))
                try check(!panel.ignoresMouseEvents,"Empty-state Quick Note button registers as an interactive native hit area")
                for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                    let event=NSEvent.mouseEvent(with:type,location:addWindowPoint,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:type == .leftMouseDown ? 1:0)!
                    panel.sendEvent(event);try await Task.sleep(nanoseconds:120_000_000)
                }
                let composerVisible=try await web.evaluateJavaScript("!!document.querySelector('[data-native-region=__composer] textarea')") as? Bool
                try check(composing && composerVisible==true,"Clicking the empty-state Quick Note button in real WKWebView opens the composer")
                _ = try await web.evaluateJavaScript("dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}))")
                try await Task.sleep(nanoseconds:150_000_000)
                try check(!composing,"Escape closes the Quick Note composer")
                #if APP_STORE
                checks += try await checkAppStore()
                #endif
                checks += try checkHotKeyTransaction()
                try (checks.joined(separator:"\n")+"\n").write(to:directory.appendingPathComponent("macos-smoke.txt"),atomically:true,encoding:.utf8)
                if CommandLine.arguments.contains("--keep-open") {reveal(focus:false);pinNotes()}else{NSApp.terminate(nil)}
            }catch{fatal(error)}
        }
    }
    func checkHotKeyTransaction() throws -> [String] {
        func key(_ number:Int)->Shortcut{Shortcut(key:"F\(number)",shift:true,meta:true)}
        let subject=HotKeys(),competitor=HotKeys(),probe=HotKeys()
        let original=AppPreferences(textShortcut:key(3),openShortcut:key(1))
        try subject.apply(original);try competitor.apply(AppPreferences(textShortcut:key(7),openShortcut:key(5)))
        var failed=false
        do{try subject.apply(AppPreferences(textShortcut:key(7),openShortcut:key(1)))}catch{failed=true}
        guard failed else{throw StoreError.invalidConfiguration("A conflicting global shortcut must be rejected")}
        failed=false
        do{try probe.apply(AppPreferences(textShortcut:key(3),openShortcut:key(9)))}catch{failed=true}
        guard failed else{throw StoreError.invalidConfiguration("A rejected shortcut change must restore the original registration")}
        try probe.apply(AppPreferences(textShortcut:key(8),openShortcut:key(9)))
        let resolved=try subject.resolve(AppPreferences(textShortcut:key(7),openShortcut:key(5)))
        guard resolved.changes.count==2,resolved.preferences.textShortcut != key(7),resolved.preferences.openShortcut != key(5) else{throw StoreError.invalidConfiguration("Both occupied shortcuts must receive registered alternatives")}
        failed=false
        do{try probe.apply(AppPreferences(textShortcut:resolved.preferences.textShortcut,openShortcut:key(9)))}catch{failed=true}
        guard failed else{throw StoreError.invalidConfiguration("Reported fallback must actually be registered")}
        let manual=try subject.resolve(AppPreferences(textShortcut:resolved.preferences.textShortcut,openShortcut:resolved.preferences.textShortcut),editing:.open)
        guard manual.preferences.textShortcut==resolved.preferences.textShortcut,manual.changes.count==1,manual.changes[0].target == .open else{throw StoreError.invalidConfiguration("Changing one shortcut must preserve the other action")}
        subject.suspend();try probe.apply(manual.preferences)
        try probe.apply(AppPreferences(textShortcut:key(8),openShortcut:key(9)));try subject.apply(manual.preferences)
        return ["PASS: Real macOS global hotkey conflicts retain the previous text shortcut","PASS: Both occupied shortcuts receive alternatives that are actually registered","PASS: Rebinding one action preserves the other; recording releases and restores both registrations"]
    }
    func checkClipboardIntake(sample:Data) async throws -> [String] {
        let clipboard=NSPasteboard(name:NSPasteboard.Name("app.snapslot.smoke"))
        func check(_ condition:Bool,_ title:String) throws -> String {guard condition else {throw NSError(domain:"SnapSlot.IntakeSmoke",code:1,userInfo:[NSLocalizedDescriptionKey:title])};return "PASS: "+title}
        clipboard.clearContents();clipboard.setData(sample,forType:.png)
        let intake=ClipboardIntake(clipboard:clipboard)
        var received:[Data]=[],checks:[String]=[]
        intake.onImage={payload in received.append(payload.pngData)};intake.start();clipboardIntake=intake
        defer{intake.stop();clipboardIntake=nil;clipboard.clearContents()}
        try await Task.sleep(nanoseconds:650_000_000)
        checks.append(try check(received.isEmpty,"Clipboard image intake ignores the launch clipboard"))
        clipboard.clearContents();clipboard.setString("Ordinary copied text",forType:.string)
        try await Task.sleep(nanoseconds:650_000_000)
        checks.append(try check(received.isEmpty,"Ordinary copied text is not collected automatically"))
        let file=testingDataRoot!.appendingPathComponent("image-file.png");try sample.write(to:file)
        clipboard.clearContents();clipboard.writeObjects([file as NSURL])
        try await Task.sleep(nanoseconds:650_000_000)
        checks.append(try check(received.isEmpty,"File URLs and newly saved files are not imported"))
        clipboard.clearContents();clipboard.setData(sample,forType:.png)
        try await Task.sleep(nanoseconds:750_000_000)
        checks.append(try check(received.count==1,"A new clipboard image is received once"))
        let own=try store.addPNG(sample,title:"Test",display:displayID(activeScreen));try copy(own);store.remove(id:own.id)
        try await Task.sleep(nanoseconds:650_000_000)
        checks.append(try check(received.count==1,"Copying a native note does not feed it back into the inbox"))
        intake.stop();clipboard.clearContents();clipboard.setData(sample,forType:.png)
        try await Task.sleep(nanoseconds:600_000_000)
        checks.append(try check(received.count==1,"Turning automatic intake off stops receiving clipboard images"))
        return checks
    }
    func fatal(_ error:Error){startupFailed=true;fputs("SnapSlot: \(error)\n",stderr);if testing{exit(1)};let alert=NSAlert(error:error);alert.runModal();NSApp.terminate(nil)}
    func applicationWillTerminate(_ notification:Notification){
        shortcutRecording.end();hover?.invalidate();dismiss?.invalidate();hideWork?.cancel();clipboardIntake?.stop();closeAllFloats()
        if let globalMonitor{NSEvent.removeMonitor(globalMonitor)};if let localMonitor{NSEvent.removeMonitor(localMonitor)}
        web?.configuration.userContentController.removeScriptMessageHandler(forName:"snapslot");settingsWeb?.configuration.userContentController.removeScriptMessageHandler(forName:"snapslot")
        hotkeys=nil;store?.cleanup();if !startupFailed,let web,readyViews.contains(ObjectIdentifier(web)),let restoredHandoff {try? FileManager.default.removeItem(at:restoredHandoff)};if let testingDataRoot {try? FileManager.default.removeItem(at:testingDataRoot)}
        NSWorkspace.shared.notificationCenter.removeObserver(self);NotificationCenter.default.removeObserver(self)
    }
}
let application=NSApplication.shared
let delegate=AppDelegate()
application.delegate=delegate
withExtendedLifetime(delegate) { application.run() }
