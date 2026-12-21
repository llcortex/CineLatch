import Cocoa
import WebKit

extension App: NSMenuItemValidation {
    func installMenus() {
        let bar = NSMenu()
        func section(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            let item = NSMenuItem()
            bar.addItem(item)
            item.submenu = menu
            return menu
        }
        func command(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        let main = section("CineLatch")
        command(main, "About CineLatch", #selector(about))
        main.addItem(.separator())
        main.addItem(withTitle: "Quit CineLatch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = section("File")
        command(file, "New Project…", #selector(newProject), "n")
        command(file, "Open…", #selector(openProject), "o")
        let recent=file.addItem(withTitle:"Open Recent",action:nil,keyEquivalent:"")
        recent.submenu=recentMenu
        command(file,"Welcome to CineLatch",#selector(home))
        file.addItem(.separator())
        command(file,"Save",#selector(saveProject),"s")
        command(file,"Save As…",#selector(copyProject),"s")
        file.items.last?.keyEquivalentModifierMask=[.command,.shift]
        command(file,"Relink Media…",#selector(relink))
        file.addItem(.separator())
        command(file, "Export…", #selector(exportProject), "e")
        file.addItem(.separator())
        file.addItem(withTitle: "Exit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")

        let edit = section("Edit")
        for (label, action, key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: label, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        let help = section("Help")
        command(help, "Documentation", #selector(documentation), "?")
        help.addItem(.separator())
        command(help, "About CineLatch", #selector(about))
        NSApp.mainMenu = bar
        NSApp.helpMenu = help
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(about) || item.action == #selector(documentation) { return true }
        return ready && !busy && window.attachedSheet == nil &&
            (![#selector(exportProject),#selector(saveProject),#selector(copyProject),#selector(relink)].contains(where:{$0==item.action}) || (!selected.isEmpty && !onHome))
    }

    @objc func newProject() { send("command", "new") }
    @objc func openProject() { send("command", "open") }
    @objc func exportProject() { send("command", "export") }

    @objc func home(){send("command","home")}
    @objc func saveProject(){send("command","save")}
    @objc func copyProject(){send("command","saveAs")}
    @objc func relink(){send("command","relink")}

    func savePanel(_ dir:URL) {
        let panel = NSSavePanel()
        panel.title = "Export Short"
        panel.prompt = "Export"
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.canCreateDirectories = true
        panel.message = "Vertical video · 1080 × 1920 · 30 fps · H.264 + AAC"
        let info=json(dir.appendingPathComponent("analysis.json")) as? [String:Any]
        let title = projectName(dir) as NSString
        panel.nameFieldStringValue = title.deletingPathExtension.replacingOccurrences(of:"/",with:"-") + " - Short.mp4"
        guard panel.runModal() == .OK, let url=panel.url else { return }
        guard selected == (json(current) as? String), rev == selected+stamp(dir) else {
            refresh(true); send("error","The project changed. Check the timeline and export again.");return
        }
        let target=url.resolvingSymlinksInPath().standardizedFileURL.path
        let source=(info?["path"] as? String).map { URL(fileURLWithPath:$0).resolvingSymlinksInPath().standardizedFileURL.path }
        guard target != source, !target.hasPrefix(dir.resolvingSymlinksInPath().path+"/"), !target.hasPrefix(lib.resolvingSymlinksInPath().path+"/") else {
            send("error","Choose a new file outside CineLatch’s Projects folder to protect the source and previews.");return
        }
        execute(["export"], destination:url)
    }

    func deliver(from dir:URL,to url:URL) throws {
        guard let latest=json(dir.appendingPathComponent("latest.json")) as? [String:Any],
              let filename=latest["file"] as? String, filename.hasSuffix(".mp4"), !filename.contains("/") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let manager=FileManager.default
        let temp=url.deletingLastPathComponent().appendingPathComponent(".cinelatch-\(UUID().uuidString).mp4")
        defer {try? manager.removeItem(at:temp)}
        try manager.copyItem(at:dir.appendingPathComponent(filename),to:temp)
        if manager.fileExists(atPath:url.path) {
            _ = try manager.replaceItemAt(url,withItemAt:temp)
        } else {
            try manager.moveItem(at:temp,to:url)
        }
    }

    @objc func about() {
        let panel = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
        panel.messageText = "CineLatch"
        panel.informativeText = "Version " + version
        panel.icon = NSApp.applicationIconImage
        let credits = NSStackView()
        credits.orientation = .vertical
        credits.alignment = .centerX
        credits.spacing = 6
        if let author = Bundle.main.object(forInfoDictionaryKey: "CineLatchAuthor") as? String,
           let profile = Bundle.main.object(forInfoDictionaryKey: "CineLatchAuthorURL") as? String {
            credits.addArrangedSubview(creditLink("Author · " + author, url: profile))
        }
        credits.addArrangedSubview(creditLink("by llcortex.ai", url: "https://llcortex.ai"))
        credits.setFrameSize(credits.fittingSize)
        panel.accessoryView = credits
        panel.addButton(withTitle:"OK")
        panel.runModal()
    }

    private func creditLink(_ title: String, url: String) -> NSButton {
        let button = NSButton(title: title, target: self, action: #selector(openCredit(_:)))
        button.isBordered = false
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: NSColor.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue,
            .font: NSFont.systemFont(ofSize: 14)])
        button.identifier = NSUserInterfaceItemIdentifier(url)
        button.toolTip = url
        button.sizeToFit()
        return button
    }

    @objc func openCredit(_ sender: NSButton) {
        guard let value = sender.identifier?.rawValue, let url = URL(string: value),
              url.scheme == "https" else { return }
        NSWorkspace.shared.open(url)
    }

    @objc func documentation() {
        if let guide=guide { guide.makeKeyAndOrderFront(nil);return }
        let frame=NSRect(x:0,y:0,width:630,height:620)
        let panel=NSWindow(contentRect:frame,styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        panel.title="CineLatch Documentation"
        panel.isReleasedWhenClosed=false
        panel.minSize=NSSize(width:400,height:350)
        panel.appearance=window?.appearance
        let scroll=NSTextView.scrollableTextView()
        let text=scroll.documentView as! NSTextView
        text.isEditable=false
        text.textContainerInset=NSSize(width:26,height:22)
        text.isAutomaticLinkDetectionEnabled=false
        let guideText=NSMutableAttributedString()
        let body=(try? String(contentsOf:Bundle.main.url(forResource:"Guide",withExtension:"txt")!,encoding:.utf8)) ?? ""
        for line in body.split(separator:"\n") {
            let title=line.hasPrefix("# ")
            let heading=line.hasPrefix("## ")
            let style=NSMutableParagraphStyle()
            style.lineSpacing=3;style.paragraphSpacing=9
            style.paragraphSpacingBefore=heading ? 12:0
            guideText.append(NSAttributedString(string:String(line.dropFirst(title ? 2 : heading ? 3:0))+"\n",attributes:[
                .font:NSFont.systemFont(ofSize:title ? 25 : heading ? 17:14,weight:title || heading ? .semibold:.regular),
                .foregroundColor:heading ? NSColor.systemTeal:NSColor.labelColor,.paragraphStyle:style]))
        }
        text.textStorage?.setAttributedString(guideText)
        text.usesFindBar=true
        panel.contentView=scroll;panel.center();panel.makeKeyAndOrderFront(nil);guide=panel
    }
}
