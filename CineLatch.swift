import Cocoa
import WebKit
import UniformTypeIdentifiers


let lib = root.appendingPathComponent("Projects")
let current = root.appendingPathComponent("current.json")
func json(_ url:URL) -> Any? {
    guard let data = try? Data(contentsOf:url) else {return nil}
    return try? JSONSerialization.jsonObject(with:data,options:.fragmentsAllowed)
}
class App:NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    var window:NSWindow!
    var web:WKWebView!
    var delivered:URL?
    var guide:NSWindow?
    var ready=false
    var onHome=true
    var pending:String?
    var previewDir=""
    var previewToken=""
    let recentMenu=NSMenu(title:"Open Recent")
    var busy=false
    var rev=""
    var selected=""
    var task:Process?
    func applicationDidFinishLaunching(_ notification:Notification) {
        prepareEditor()
    }
    func showEditor() {
        let config=WKWebViewConfiguration()
        config.userContentController.add(self,name:"cinelatch")
        config.mediaTypesRequiringUserActionForPlayback=[]
        web=WKWebView(frame:.zero,configuration:config)
        web.navigationDelegate=self
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1410,height:880),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="CineLatch"
        window.appearance=NSAppearance(named:.darkAqua)
        window.minSize=NSSize(width:970,height:690)
        window.delegate=self;window.contentView=web
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        web.loadFileURL(root.appendingPathComponent("index.html"),allowingReadAccessTo:root)
        Timer.scheduledTimer(withTimeInterval:1,repeats:true){ _ in self.refresh() }
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        decisionHandler(action.request.url==root.appendingPathComponent("index.html") ? .allow : .cancel)
    }
    func send(_ name:String,_ value:Any){
        web.callAsyncJavaScript("window.receive(eventName,payload)", arguments:["eventName":name,"payload":value],in:nil,in:.page){ result in
            if case .failure(let err)=result { NSLog("%@",err.localizedDescription) }
        }
    }
    func stamp(_ dir:URL)->String{
        ["edit.json","latest.json","analysis.json"].map { String(describing:try? dir.appendingPathComponent($0).resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) }.joined()
    }
    func refresh(_ force:Bool=false){
        guard ready,!onHome,!busy,let id=json(current) as? String,let dir=project(id) else {return}
        let key=id+stamp(dir)
        if !force && rev==key{return}
        guard let a=json(dir.appendingPathComponent("analysis.json")),let e=json(dir.appendingPathComponent("edit.json")) else{return}
        var latest=json(dir.appendingPathComponent("latest.json")) as? [String:Any]
        if let f=latest?["file"] as? String,!f.contains("/"),f.hasSuffix(".mp4"),regular(dir.appendingPathComponent(f)) {} else {latest=nil}
        let prefix:String
        do {prefix=try preview(dir,latest?["file"] as? String)}
        catch {welcome();send("error","Unable to load preview. "+error.localizedDescription);return}
        rev=key;selected=id
        window.title=projectName(dir)+" — CineLatch"
        window.representedURL=isPackage(dir) ? dir:nil
        let missing = !fm.fileExists(atPath:(a as? [String:Any])?["path"] as? String ?? "")

        let list=savedProjects()
        updateRecentMenu(list)
        send("project",["id":id,"a":a,"e":e,"list":list,"latest":latest as Any? ?? NSNull(),"prefix":prefix,"token":previewToken,"missing":missing] as [String:Any])
    }
    func execute(_ args:[String], destination:URL? = nil) {
        let exportingDir=project(selected)
        let proc=Process();task=proc;busy=true
        proc.currentDirectoryURL=root
        proc.executableURL=root.appendingPathComponent(packaged ? "runtime-v1/bin/python" : ".venv/bin/python")
        if packaged {
            var env=ProcessInfo.processInfo.environment
            env["PATH"]=root.appendingPathComponent("runtime-v1/bin").path+":/usr/bin:/bin:/usr/sbin:/sbin"
            env["CINELATCH_PACKAGED"]="1"
            env["PYTHONNOUSERSITE"]="1"
            env.removeValue(forKey:"PYTHONPATH")
            env.removeValue(forKey:"PYTHONHOME")
            proc.environment=env
        }
        proc.arguments=["-u","editor.py"]+args+(args.first=="import" ? []:["--project",selected])
        let output=Pipe(),err=Pipe();proc.standardOutput=output;proc.standardError=err
        send("work","Starting…")
        output.fileHandleForReading.readabilityHandler={ f in
            let data=f.availableData
            if data.isEmpty{f.readabilityHandler=nil;return}
            if let msg=String(data:data,encoding:.utf8)?.split(separator:"\n").last.map(String.init){
                DispatchQueue.main.async{if self.busy{ self.send("work",msg) }}
            }
        }
        proc.terminationHandler={ process in
            let log=String(data:err.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? ""
            DispatchQueue.main.async{
                self.busy=false;self.task=nil;self.send("work","")
                defer { if let next=self.pending {self.pending=nil;self.switchProject(next)} }
                if process.terminationStatus != 0 { self.send("error",String(log.suffix(460))) }
                else {
                    if ["copy","import"].contains(args.first ?? ""),let key=json(current) as? String {self.switchProject(key)}
                    else {self.refresh(true)}
                    if let destination=destination,let dir=exportingDir {
                        do {
                            try self.deliver(from:dir,to:destination)
                            self.delivered=destination;self.send("done",destination.path)
                        } catch { self.send("error","The project copy was rendered, but saving the chosen file failed. " + error.localizedDescription) }
                    }
                }
            }
        }
        do{try proc.run()}catch{busy=false;send("work","");send("error",error.localizedDescription)}
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage){
        guard message.frameInfo.isMainFrame,let b=message.body as? [String:Any],let act=b["action"] as? String else{return}
        if act=="ready"{startUI();return}
        if busy{return}
        if act=="reveal",let url=delivered {NSWorkspace.shared.activateFileViewerSelecting([url]);return}
        if act=="home"{welcome();return}
        if act=="open"{chooseProject();return}
        let limit=String(min(180,max(6,b["limit"] as? Int ?? 60)))
        if act=="import"{
            let panel=NSOpenPanel();panel.allowedContentTypes=[.movie,.video,.mpeg4Movie,.quickTimeMovie]
            if panel.runModal() == .OK,let url=panel.url,let dest=projectDestination(url.deletingPathExtension().lastPathComponent){
                execute(["import",url.path,"--language",b["lang"] as? String ?? "auto","--limit",limit,"--destination",dest.path])
            };return
        }
        if act=="switch",let key=b["key"] as? String {switchProject(key);return}
        guard let dir=project(selected),b["id"] as? String==selected else{return}
        do{
            if ["save","saveAs"].contains(act),let edit=b["edit"] as? [String:Any]{
                if rev != selected+stamp(dir){refresh(true);send("error","Project changed on disk. Reloaded the latest edit.");return}
                try JSONSerialization.data(withJSONObject:edit,options:[.prettyPrinted,.sortedKeys]).write(to:dir.appendingPathComponent("edit.json"),options:.atomic)
                rev=selected+stamp(dir)
                send("saved",projectName(dir))
                if act=="saveAs",let dest=projectDestination(projectName(dir)+" Copy"){execute(["copy",dest.path])}
            }
            if act=="draft"{execute(["draft","--limit",limit])}
            if act=="relink"{relinkMedia(dir)}
            if act=="export"{
                if let a=json(dir.appendingPathComponent("analysis.json")) as? [String:Any],let path=a["path"] as? String,fm.fileExists(atPath:path){savePanel(dir)}
                else {relinkMedia(dir)}
            }
            if act=="show"{
                var url=dir.appendingPathComponent("edit.json")
                if let meta=json(dir.appendingPathComponent("latest.json")) as? [String:Any],let name=meta["file"] as? String,!name.contains("/"){url=dir.appendingPathComponent(name)}
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }catch{send("error",error.localizedDescription)}
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {window != nil}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if busy && web == nil {return .terminateCancel}
        if busy {send("error","Please let processing finish before closing.");return .terminateCancel}
        return .terminateNow
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{!busy}
}
let app=NSApplication.shared
let delegate=App()
app.delegate=delegate
app.setActivationPolicy(.regular)
delegate.installMenus()
app.run()
