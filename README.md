# CineLatch 1.1.1

A local video editor for Apple silicon Macs by [llcortex.ai](https://llcortex.ai). Turn long videos into vertical Shorts with automatic drafts, face tracking and captions.

## Install on a Mac

[Download CineLatch 1.1.1 for Apple silicon](https://github.com/llcortex/CineLatch/releases/download/v1.1.1/CineLatch-1.1.1-arm64.dmg) · [Release notes and SHA-256 checksum](https://github.com/llcortex/CineLatch/releases/tag/v1.1.1)

This preview targets macOS 14 or later on M-series Macs. It is ad-hoc signed and has no Apple notarization. macOS may block opening it. Review [Apple’s guidance](https://support.apple.com/en-us/102445) and verify the source and checksum before deciding whether to open it.

1. Open the disk image, drag CineLatch into Applications and eject the image.
2. Open CineLatch from Applications. Choose **Download & Install**. Allow several minutes, a network connection and 3 GB free for setup.
3. Create a new project or open a saved project. Keep your original media available for export.

The first launch downloads about 800 MB of prebuilt dependencies and models. No Homebrew, Xcode or ChatGPT account is needed for this installation. Micromamba installs the environment from conda-forge. The installer verifies pinned downloads and stores tools, models, settings and previews in `~/Library/Application Support/CineLatch`. Project packages default to `~/Movies/CineLatch`. Setup logs can contain local paths. Avoid sharing them publicly.

## Build from source

Install Apple’s Command Line Tools and Homebrew. From Terminal, run

    git clone https://github.com/llcortex/CineLatch.git
    cd CineLatch
    bash setup.command

The script installs dependencies, downloads models and builds the app locally. See [setup details](#setting-up-another-mac) before running it.

## Using CineLatch

Use File → New Project (⌘N) to import, Open (⌘O) to return to a saved timeline, Export (⌘E) to choose an MP4 destination, and Exit to close. Help → Documentation opens the built-in guide. Help → About CineLatch shows the version and llcortex.ai link.

Open CineLatch.app in this folder. Keep the app beside its source and resources. The app uses files in this directory at runtime.

## Projects

Name the project and choose where to save it. The default is ~/Movies/CineLatch. Each .cinelatch package holds the timeline, analysis and preview. Keep the original video available for full-quality export.
Open a recent project from the welcome screen, choose File → Open (⌘O), or double-click a .cinelatch project in Finder. Edits save automatically. File → Save (⌘S) saves immediately. Use Save As (⇧⌘S) to make a separate copy or convert an older project. If the original moves, choose File → Relink Media and select it again.

## Editing

1. Choose New Project, select the spoken language and set a target of 6–180 seconds. The app reads the original in place. Keep it available for export.
2. Use Source to scrub the full timeline. Add a clip at the playhead or select a story beat and use Set in and Set out. Times are source seconds. Short previews the assembled sequence. Use the arrows in Clip settings to reorder it.
3. Check the hook, face position and captions. Clear Follow face to adjust the centre of the crop. Custom text replaces a clip's transcript. Split clips for shorter caption beats. Auto cut replaces the sequence. Undo is available during the session.
4. Export MP4 renders from the original. Last export plays the rendered file, including the final transitions and mix. The success window reveals the chosen destination in Finder. The timeline’s Show in Finder button reveals the project copy or edit.json before the first export.

The draft uses multilingual Whisper Turbo with voice activity detection, audio energy, motion, detected faces and phrase scoring. It analyses the full audio and samples visuals four times a second. It estimates timing within phrases. Inspect transcription, especially Hinglish and names. Camera movement, multiple faces and occlusion may require manual framing. HDR is converted to SDR. Large imports need local space for a preview and scratch files.

## Editing with Codex

Open a project and ask Codex in this workspace to review the source, change the story and export. There is no always-on chat connection or cloud key. The app detects edits made through the CLI. From this directory run

    .venv/bin/python editor.py inspect
    .venv/bin/python editor.py import "/path/to/video.mov" --language hi --limit 45
    .venv/bin/python editor.py draft --limit 30
    .venv/bin/python editor.py apply /absolute/path/new-edit.json
    .venv/bin/python editor.py export

current.json records the active package path or a legacy Projects folder ID. Use --destination "/path/to/New.cinelatch" on import or --project "/path/to/New.cinelatch" for an existing project. analysis.json contains the original path, word estimates, waveform and sampled positions. Copy edit.json to a new file, edit its clips in playback order and use apply to validate and replace the active edit. Avoid competing changes in the app while running CLI operations. Each clip has start and end in source seconds, label, focus (null for automatic, 0–1 for horizontal centre), transition (cut or dip), sound (boolean) and optional caption. An empty caption silences text for that clip. The first clip is the hook. Keep it within three seconds. Top-level captions toggles overlay, accent is an RGB hex colour and limit controls redrafting. Exports are uniquely named. No publishing is performed.

## Source and local requirements

Projects.swift and packages.py handle project storage. Menus.swift defines the native menus and save panel. Guide.txt supplies the bundled documentation. CineLatch.swift hosts the local WebKit editor and launches processing. index.html, style.css and app.js implement the timeline. media.py analyses inputs and drafts the sequence. transcribe.py wraps whisper-cli. editor.py validates, animates captions and renders via FFmpeg. Use bash build.sh to rebuild the Mac executable and ad-hoc sign it. Python and web changes do not require recompiling. Relaunch after changing web assets.

Requires Apple command-line build tools, Python 3.13 with a .venv here, Homebrew FFmpeg with libx264, libass and zscale, and whisper.cpp. Python dependencies are in requirements.txt. Models in this installation are OpenCV Zoo face_detection_yunet_2023mar.onnx as face.onnx, ggml-large-v3-turbo-q5_0.bin as speech/turbo.bin and ggml-silero-v6.2.0.bin as speech/vad.bin. Run .venv/bin/python tests.py for unit tests. smoke.py reimports the active proxy in a temporary folder and tests rendering with spoken Hindi. Projects contain private media and transcripts.

## Setting up another Mac from source

Extract the source zip in a writable folder. Install Apple's command line tools and Homebrew on an Apple Silicon Mac. Run `bash setup.command` inside the CineLatch folder. This downloads dependencies and roughly 550 MB of models, then compiles locally. There is no ChatGPT dependency. The install script has not been tested on a second Mac. Keep CineLatch.app in this folder. Do not share your live Projects directory with other users.

Use `.venv/bin/python audit.py` for a read-only timeline report. It lists each source range, detected faces and displayed caption text. Use it to review transcription errors and compare the cut against the original. Automatic edits rank candidate speech segments and move the top-scoring opening to the front. Remaining selected moments play in source order. Auto cut does not reason about the complete narrative. Review the cut before publishing.

## Build the preview disk image

Run `bash release.sh` on Apple silicon with Swift and the macOS command line tools installed. The script stages an explicit file list, signs locally, creates a DMG, verifies it and writes a SHA-256 checksum. The last line prints the output path. This process does not notarize the app.

## License

CineLatch source code is available under the [MIT License](LICENSE).
The [brand assets](BRAND.md) have separate terms. Third-party tools, libraries
and models retain their own licenses. Review their terms before redistribution.
