import Cocoa

let payload = Bundle.main.resourceURL!.appendingPathComponent("Editor", isDirectory:true)
let packaged = FileManager.default.fileExists(atPath:payload.appendingPathComponent("runtime.sh").path)
let root = packaged ? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("CineLatch",isDirectory:true) : Bundle.main.bundleURL.deletingLastPathComponent()

extension App {
    func prepareEditor() {
        guard packaged else { showEditor(); return }
        do {
            try fm.createDirectory(at:root,withIntermediateDirectories:true)
            // Refresh only files supplied by this release. Projects and user settings stay intact.
            for case let file as URL in fm.enumerator(at:payload,includingPropertiesForKeys:nil)! {
                let dest = root.appendingPathComponent(String(file.path.dropFirst(payload.path.count+1)))
                if try file.resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true {
                    try fm.createDirectory(at:dest,withIntermediateDirectories:true)
                } else {
                    try Data(contentsOf:file).write(to:dest,options:.atomic)
                }
            }
            let required = [".ready-v1","runtime-v1/bin/python","runtime-v1/bin/ffmpeg","runtime-v1/bin/ffprobe","runtime-v1/bin/whisper-cli","speech/turbo.bin","speech/vad.bin","face.onnx"]
            if required.allSatisfy({fm.fileExists(atPath:root.appendingPathComponent($0).path)}) {showEditor();return}
            NSApp.activate(ignoringOtherApps:true)
            let prompt = NSAlert()
            prompt.messageText="Set up CineLatch"
            prompt.informativeText="Download about 800 MB of editing tools and models from conda-forge, GitHub and Hugging Face. Allow 3 GB of free space. Your videos stay on your Mac."
            prompt.addButton(withTitle:"Download & Install")
            prompt.addButton(withTitle:"Quit")
            guard prompt.runModal() == .alertFirstButtonReturn else {NSApp.terminate(nil);return}
            let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:430,height:125),styleMask:[.titled],backing:.buffered,defer:false)
            panel.title="Setting up CineLatch"
            let label=NSTextField(labelWithString:"Installing editing tools. This can take several minutes.")
            label.frame=NSRect(x:24,y:72,width:390,height:28)
            let bar=NSProgressIndicator(frame:NSRect(x:24,y:44,width:382,height:16))
            bar.isIndeterminate=true
            panel.contentView?.addSubview(label)
            panel.contentView?.addSubview(bar)
            panel.center();panel.makeKeyAndOrderFront(nil);bar.startAnimation(nil)
            let job=Process()
            task=job;busy=true
            job.executableURL=URL(fileURLWithPath:"/bin/bash")
            job.arguments=[payload.appendingPathComponent("runtime.sh").path,root.path]
            let log=root.appendingPathComponent("setup.log")
            try Data().write(to:log)
            let out=try FileHandle(forWritingTo:log)
            job.standardOutput=out;job.standardError=out
            let timer=Timer.scheduledTimer(withTimeInterval:1,repeats:true){ _ in
                if let data=try? String(contentsOf:log,encoding:.utf8),data.contains("Downloading speech") {
                    label.stringValue="Downloading and verifying speech and face models…"
                }
            }
            job.terminationHandler={ process in
                DispatchQueue.main.async {
                    timer.invalidate();panel.orderOut(nil)
                    self.task=nil;self.busy=false
                    if process.terminationStatus == 0 {self.showEditor()}
                    else {
                        let alert=NSAlert()
                        alert.messageText="Setup could not finish"
                        alert.informativeText="Check your connection and free space, then reopen CineLatch to retry."
                        alert.addButton(withTitle:"Quit");alert.addButton(withTitle:"Show Log")
                        if alert.runModal() == .alertSecondButtonReturn {NSWorkspace.shared.activateFileViewerSelecting([log])}
                        NSApp.terminate(nil)
                    }
                }
            }
            try job.run()
        } catch {
            busy=false
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
        }
    }
}
