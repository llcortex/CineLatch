import Cocoa
import UniformTypeIdentifiers

let projectType = UTType(exportedAs:"ai.llcortex.cinelatch.project", conformingTo:.package)
let legacyType = UTType(importedAs:"local.fridgemagnet.cutroom.project", conformingTo:.package)
func isPackage(_ url:URL)->Bool { ["cinelatch","cutroom"].contains(url.pathExtension.lowercased()) }
let movies = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/CineLatch",isDirectory:true)
let historyURL = root.appendingPathComponent("recents.json")
let fm = FileManager.default

func project(_ key:String) -> URL? {
    if key.range(of:"^[0-9]{8}-[0-9]{6}-[a-f0-9]{5}$",options:.regularExpression) != nil {
        return lib.appendingPathComponent(key,isDirectory:true)
    }
    guard key.hasPrefix("/"),isPackage(URL(fileURLWithPath:key)) else{return nil}
    return URL(fileURLWithPath:key,isDirectory:true).standardizedFileURL
}
func regular(_ url:URL)->Bool {
    guard let info=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]) else{return false}
    return info.isRegularFile == true && info.isSymbolicLink != true
}
func projectName(_ dir:URL)->String {
    if isPackage(dir) {return dir.deletingPathExtension().lastPathComponent}
    return (json(dir.appendingPathComponent("analysis.json")) as? [String:Any])?["name"] as? String ?? dir.lastPathComponent
}
func validProject(_ dir:URL)->Bool {
    guard (try? dir.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true else{return false}
    return ["analysis.json","edit.json","source.mp4","strip.jpg"].allSatisfy {regular(dir.appendingPathComponent($0))}
}

extension App {
    func application(_ application:NSApplication,open urls:[URL]) {
        guard let url=urls.first, isPackage(url) else{return}
        if !ready || busy {pending=url.path;return}
        window.makeKeyAndOrderFront(nil)
        switchProject(url.path)
    }
    func startUI(){
        ready=true
        if let key=pending {pending=nil;switchProject(key)}
        else { welcome() }
    }
    func welcome(){
        onHome=true
        window.title="CineLatch"
        window.representedURL=nil
        let list=savedProjects()
        updateRecentMenu(list)
        send("welcome",list)
    }
    func remember(_ key:String){
        var keys=json(historyURL) as? [String] ?? []
        keys.removeAll{$0==key}
        keys.insert(key,at:0)
        try? JSONEncoder().encode(Array(keys.prefix(20))).write(to:historyURL,options:.atomic)
        if key.hasPrefix("/"),let dir=project(key){NSDocumentController.shared.noteNewRecentDocumentURL(dir)}
    }
    func savedProjects()->[[String:String]] {
        var keys=json(historyURL) as? [String] ?? []
        if let key=json(current) as? String {keys.insert(key,at:0)}
        for folder in [movies,movies.deletingLastPathComponent().appendingPathComponent("Cutroom")] {
            keys += ((try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []).filter(isPackage).map{$0.path}.sorted()
        }
        keys += ((try? fm.contentsOfDirectory(atPath:lib.path)) ?? []).sorted(by:>)
        var seen=Set<String>()
        return keys.compactMap {key in
            guard seen.insert(key).inserted,let dir=project(key),validProject(dir) else{return nil}
            let strip=dir.appendingPathComponent("strip.jpg")
            let thumb=(try? Data(contentsOf:strip)).map{"data:image/jpeg;base64,"+$0.base64EncodedString()} ?? ""
            return ["id":key,"name":projectName(dir),"location":(dir.path as NSString).abbreviatingWithTildeInPath,"thumb":thumb]
        }
    }
    func updateRecentMenu(_ list:[[String:String]]){
        recentMenu.removeAllItems()
        for entry in list.prefix(12) {
            let item=recentMenu.addItem(withTitle:entry["name"]!,action:#selector(openRecent(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=entry["id"];item.toolTip=entry["location"]
        }
    }
    @objc func openRecent(_ item:NSMenuItem){
        if let key=item.representedObject as? String {send("recent",key)}
    }
    func chooseProject(){
        let panel=NSOpenPanel()
        panel.title="Open CineLatch Project";panel.allowedContentTypes=[projectType,legacyType]
        panel.treatsFilePackagesAsDirectories=false
        panel.directoryURL=movies
        if panel.runModal() == .OK,let url=panel.url {switchProject(url.path)}
    }
    func projectDestination(_ suggested:String)->URL? {
        let panel=NSSavePanel()
        panel.title="Save CineLatch Project";panel.prompt="Save"
        panel.allowedContentTypes=[projectType];panel.canCreateDirectories=true
        panel.isExtensionHidden=false
        do {try fm.createDirectory(at:movies,withIntermediateDirectories:true)}
        catch {panel.directoryURL=fm.homeDirectoryForCurrentUser}
        if fm.fileExists(atPath:movies.path){panel.directoryURL=movies}
        panel.nameFieldStringValue=suggested.replacingOccurrences(of:"/",with:"-")+".cinelatch"
        panel.message="Choose a new project name and location. Keep the original video available for export."
        guard panel.runModal() == .OK,let file=panel.url else{return nil}
        if fm.fileExists(atPath:file.path) {
            send("error","That name is already in use. Choose another name to keep both projects.");return nil
        }
        return file
    }
    func switchProject(_ key:String) {
        guard let dir=project(key),validProject(dir),
              let data=json(dir.appendingPathComponent("analysis.json")) as? [String:Any],
              data["path"] is String, data["duration"] is NSNumber,
              data["words"] is [Any],data["wave"] is [Any],
              let samples=data["samples"] as? [Any],!samples.isEmpty,
              let edit=json(dir.appendingPathComponent("edit.json")) as? [String:Any],
              let clips=edit["clips"] as? [[String:Any]], !clips.isEmpty,
              clips.allSatisfy({$0["start"] is NSNumber && $0["end"] is NSNumber}) else {
            if selected.isEmpty {welcome()}
            send("error","This project is incomplete or unavailable. Choose a valid .cinelatch file.");return
        }
        do {
            try JSONEncoder().encode(key).write(to:current,options:.atomic)
            remember(key);onHome=false;refresh(true)
        } catch {send("error",error.localizedDescription)}
    }

    // Keep WebKit restricted to the app directory. Stage only the active project's
    // playable assets, never its HTML or scripts. APFS links avoid a second video copy.
    func preview(_ dir:URL,_ latest:String?) throws -> String {
        if !isPackage(dir) {return "Projects/"+dir.lastPathComponent+"/"}
        let cache=root.appendingPathComponent(".preview",isDirectory:true)
        try fm.createDirectory(at:cache,withIntermediateDirectories:true)
        var files=["source.mp4","strip.jpg"]
        if let file=latest {files.append(file)}
        if previewDir==dir.path && files.allSatisfy({regular(cache.appendingPathComponent($0))}) {return ".preview/"}
        for url in try fm.contentsOfDirectory(at:cache,includingPropertiesForKeys:nil) where regular(url) && ["mp4","jpg"].contains(url.pathExtension) {
            try fm.removeItem(at:url)
        }
        for name in files {
            let from=dir.appendingPathComponent(name),to=cache.appendingPathComponent(name)
            guard regular(from) else {throw CocoaError(.fileReadNoSuchFile)}
            do {try fm.linkItem(at:from,to:to)} catch {try fm.copyItem(at:from,to:to)}
        }
        previewDir=dir.path;previewToken=UUID().uuidString
        return ".preview/"
    }
    func relinkMedia(_ dir:URL) {
        let panel=NSOpenPanel()
        panel.title="Relink Original Video"
        panel.message="Locate the original recording. Your timeline and captions will stay in place."
        panel.allowedContentTypes=[.movie,.video,.mpeg4Movie,.quickTimeMovie]
        if panel.runModal() == .OK,let file=panel.url { execute(["relink",file.path]) }
    }
}
