import AVKit
import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct log_entry: Identifiable {
    let id = UUID()
    let ok: Bool
    let title: String
    let detail: String
}

enum app_tab {
    case make
    case pair
}

struct main_view: View {
    @State private var tab = app_tab.make
    @State private var picking = false
    @State private var picking_video = false
    @State private var busy = false
    @State private var entries: [log_entry] = []
    @State private var photo_item: PhotosPickerItem?
    @State private var video_url: URL?
    @State private var video_seconds = 0.0
    @State private var start = 0.0
    @State private var length = 3.0
    @State private var shape = maker_shape.screen
    @State private var player = AVPlayer()
    @State private var stage = ""
    @State private var making = false
    @State private var note: banner?

    var body: some View {
        screen_view {
            VStack(spacing: 16) {
                _00306_header(glyph.link, "LIVE PHOTO MAKER", "photo + video \u{2192} live photo")
                _00030_tabs()
                if let note {
                    banner_view(note: note) { self.note = nil }
                }
                ScrollView {
                    VStack(spacing: 16) {
                        if tab == .make {
                            _00040_make_panel()
                                .fileImporter(isPresented: $picking_video, allowedContentTypes: [.movie], allowsMultipleSelection: false) { result in
                                    switch result {
                                    case .success(let urls):
                                        if let url = urls.first { Task { await _00050_load_file(url) } }
                                    case .failure(let error):
                                        note = banner(ok: false, text: error.localizedDescription)
                                    }
                                }
                        } else {
                            _00021_pick_button()
                                .fileImporter(isPresented: $picking, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { result in
                                    switch result {
                                    case .success(let urls):
                                        Task { await _00001_import(urls) }
                                    case .failure(let error):
                                        note = banner(ok: false, text: error.localizedDescription)
                                    }
                                }
                            _00022_hint()
                        }
                        _00023_results()
                    }
                    .padding(2)
                }
                if busy && !stage.isEmpty { _00307_stage(stage) }
                _00024_footer()
            }
        }
        .onChange(of: photo_item) { item in
            guard let item else { return }
            photo_item = nil
            Task { await _00052_load_photo_item(item) }
        }
    }

    func _00030_tabs() -> some View {
        HStack(spacing: 8) {
            _00301_chip("MAKE", selected: tab == .make) { tab = .make }
            _00301_chip("IMPORT PAIR", selected: tab == .pair) { tab = .pair }
        }
        .disabled(busy)
    }

    func _00040_make_panel() -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $photo_item, matching: .videos) {
                    _00302_outline(glyph.photos, "FROM PHOTOS")
                }
                .buttonStyle(flat_button_style())
                Button { picking_video = true } label: {
                    _00302_outline(glyph.folder, "FROM FILES")
                }
                .buttonStyle(flat_button_style())
            }
            .disabled(busy)
            if video_url != nil {
                VideoPlayer(player: player)
                    .frame(height: 360)
                    .background(palette.card)
                    .overlay(Rectangle().stroke(palette.line, lineWidth: 2))
                    .accessibilityLabel("Video preview")
                _00042_start_slider()
                VStack(alignment: .leading, spacing: 8) {
                    _00300_label("LENGTH")
                    HStack(spacing: 8) {
                        ForEach([1.5, 2.0, 3.0], id: \.self) { value in
                            _00301_chip(value == 1.5 ? "1.5S" : "\(Int(value))S", selected: length == value) {
                                length = value
                                _00044_clamp_start()
                            }
                            .disabled(video_seconds < value)
                        }
                    }
                }
                .disabled(busy)
                VStack(alignment: .leading, spacing: 8) {
                    _00300_label("SHAPE")
                    HStack(spacing: 8) {
                        _00301_chip("SCREEN", selected: shape == .screen) { shape = .screen }
                        _00301_chip("9:16", selected: shape == .nine_sixteen) { shape = .nine_sixteen }
                        _00301_chip("KEEP", selected: shape == .keep) { shape = .keep }
                    }
                }
                .disabled(busy)
                Button { Task { await _00060_make() } } label: {
                    _00303_primary(glyph.bolt, making ? "MAKING" : "MAKE LIVE PHOTO", busy: making)
                }
                .buttonStyle(flat_button_style(busy: making))
                .disabled(busy)
            } else {
                _00304_hint("pick a video. the lock screen plays 3s at most, calm motion works best.")
            }
        }
    }

    func _00042_start_slider() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                _00300_label("START")
                Text(String(format: "%.2fs \u{2192} %.2fs", start, min(video_seconds, start + length)))
                    .font(_00011_mono(12))
                    .foregroundStyle(palette.text)
            }
            Slider(value: $start, in: 0...max(0.01, video_seconds - length), onEditingChanged: { editing in
                if !editing { _00045_preview_seek() }
            })
            .tint(palette.gold)
            .accessibilityLabel("Start")
            .accessibilityValue(String(format: "%.2f seconds", start))
            .disabled(busy || video_seconds <= length)
        }
    }

    func _00044_clamp_start() {
        start = max(0, min(start, video_seconds - length))
        _00045_preview_seek()
    }

    func _00045_preview_seek() {
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    @MainActor
    func _00050_load_file(_ url: URL) async {
        _00053_begin("loading video")
        defer { busy = false; stage = "" }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        do {
            // Off the main thread: a big video would freeze the screen.
            try await Task.detached { try FileManager.default.copyItem(at: url, to: dst) }.value
            await _00051_use_video(dst)
        } catch {
            note = banner(ok: false, text: "could not read the video: \(error.localizedDescription)")
        }
    }

    @MainActor
    func _00051_use_video(_ url: URL) async {
        let seconds = (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0
        guard seconds > 0 else {
            note = banner(ok: false, text: "could not read the video length")
            return
        }
        guard seconds > 1.5 else {
            note = banner(ok: false, text: String(format: "the video is %.2fs long, it has to be longer than 1.5s", seconds))
            return
        }
        video_url = url
        video_seconds = seconds
        length = seconds >= 3 ? 3 : (seconds >= 2 ? 2 : 1.5)
        start = max(0, (seconds - length) / 2)
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        _00045_preview_seek()
    }

    @MainActor
    func _00052_load_photo_item(_ item: PhotosPickerItem) async {
        _00053_begin("loading video")
        defer { busy = false; stage = "" }
        do {
            if let movie = try await item.loadTransferable(type: picked_movie.self) {
                await _00051_use_video(movie.url)
            } else {
                note = banner(ok: false, text: "that item is not a video")
            }
        } catch {
            note = banner(ok: false, text: "could not read the video: \(error.localizedDescription)")
        }
    }

    @MainActor
    func _00053_begin(_ text: String) {
        busy = true
        stage = text
        note = nil
    }

    @MainActor
    func _00060_make() async {
        guard let url = video_url else { return }
        _00053_begin("asking for Photos access")
        making = true
        defer { busy = false; making = false; stage = "" }
        player.pause()
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            note = banner(ok: false, text: "no access: allow Photos in Settings > Live Photo Maker")
            return
        }
        let chosen_start = start
        let chosen_length = length
        let chosen_shape = shape
        do {
            let report: @Sendable (String) -> Void = { text in
                Task { @MainActor in stage = text }
            }
            let result = try await Task.detached(priority: .userInitiated) {
                try await live_maker._00100_make(video: url, start: chosen_start, length: chosen_length,
                                                 shape: chosen_shape, report: report)
            }.value
            stage = "saving to Photos"
            try await _00004_save(still: result.still, movie: result.movie)
            let detail = String(format: "%.2fs, %ldx%ld, saved to Photos", result.seconds, Int(result.size.width), Int(result.size.height))
            entries.insert(log_entry(ok: true, title: "LIVE PHOTO", detail: detail), at: 0)
            note = banner(ok: true, text: "live photo saved to Photos")
        } catch {
            let ns = error as NSError
            let detail = error is maker_error ? error.localizedDescription : "\(ns.domain) \(ns.code): \(ns.localizedDescription)"
            entries.insert(log_entry(ok: false, title: "MAKE FAILED", detail: detail), at: 0)
            note = banner(ok: false, text: detail)
        }
    }

    func _00021_pick_button() -> some View {
        Button { picking = true } label: {
            _00303_primary(glyph.folder, busy ? "SAVING" : "PICK FILES", busy: busy)
        }
        .buttonStyle(flat_button_style(busy: busy))
        .disabled(busy)
    }

    func _00022_hint() -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                _00309_icon(glyph.image, 14)
                Text("+").font(_00012_mono_bold(14)).accessibilityHidden(true)
                _00309_icon(glyph.film, 14)
            }
            .foregroundStyle(palette.gold)
            Text("pick the photo and video of each pair, same name. many pairs at once is fine.")
                .font(_00011_mono(12))
                .foregroundStyle(palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        ._00308_card()
    }

    func _00023_results() -> some View {
        VStack(spacing: 8) {
            if entries.isEmpty && tab == .pair {
                Text("nothing imported yet")
                    .font(_00011_mono(12))
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
            }
            if !entries.isEmpty { _00300_label("RESULTS") }
            ForEach(entries) { entry in
                row_view(icon: entry.ok ? glyph.check : glyph.warn, color: entry.ok ? palette.gold : palette.red,
                         title: entry.title, detail: entry.detail, one_line: false)
                    ._00308_card(entry.ok ? palette.line : palette.red)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(entry.ok ? "" : "Error: ")\(entry.title), \(entry.detail)")
            }
        }
    }

    func _00024_footer() -> some View {
        let saved = entries.filter { $0.ok }.count
        let failed = entries.count - saved
        return HStack(spacing: 16) {
            HStack(spacing: 6) {
                _00309_icon(glyph.check, 12)
                Text("\(saved)").font(_00011_mono(12)).accessibilityLabel("\(saved) saved")
            }
            .foregroundStyle(palette.gold)
            HStack(spacing: 6) {
                _00309_icon(glyph.warn, 12)
                Text("\(failed)").font(_00011_mono(12)).accessibilityLabel("\(failed) failed")
            }
            .foregroundStyle(failed > 0 ? palette.red : palette.muted)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 24)
    }

    @MainActor
    func _00001_import(_ urls: [URL]) async {
        _00053_begin("reading files")
        defer { busy = false; stage = "" }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            note = banner(ok: false, text: "no access: allow Photos in Settings > Live Photo Maker")
            return
        }
        let files: [URL]
        do {
            files = try _00002_copy_in(urls)
        } catch {
            note = banner(ok: false, text: "could not read the files: \(error.localizedDescription)")
            return
        }
        let pairs = _00003_pair(files)
        if pairs.isEmpty {
            note = banner(ok: false, text: "no pair: need a .heic/.jpg and a .mov with the same name")
            return
        }
        var done = 0
        for (i, pair) in pairs.enumerated() {
            stage = "saving \(i + 1)/\(pairs.count)"
            let name = pair.still.deletingPathExtension().lastPathComponent
            do {
                try await _00004_save(still: pair.still, movie: pair.movie)
                entries.insert(log_entry(ok: true, title: name, detail: "saved as live photo"), at: 0)
                done += 1
            } catch {
                let ns = error as NSError
                entries.insert(log_entry(ok: false, title: name, detail: "\(ns.domain) \(ns.code): \(ns.localizedDescription)"), at: 0)
            }
        }
        if done == pairs.count {
            note = banner(ok: true, text: "\(done) live photo\(done == 1 ? "" : "s") saved to Photos")
        } else {
            note = banner(ok: false, text: "\(done) of \(pairs.count) live photo\(pairs.count == 1 ? "" : "s") saved, see the results below")
        }
    }

    func _00002_copy_in(_ urls: [URL]) throws -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var out: [URL] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let dst = dir.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: dst)
            out.append(dst)
        }
        return out
    }

    func _00003_pair(_ files: [URL]) -> [(still: URL, movie: URL)] {
        var stills: [String: URL] = [:]
        var movies: [String: URL] = [:]
        for file in files {
            let base = file.deletingPathExtension().lastPathComponent.lowercased()
            let ext = file.pathExtension.lowercased()
            if ["jpg", "jpeg", "heic", "heif"].contains(ext) {
                stills[base] = file
            } else if ["mov", "mp4"].contains(ext) {
                movies[base] = file
            }
        }
        var pairs: [(still: URL, movie: URL)] = []
        for (base, still) in stills.sorted(by: { $0.key < $1.key }) {
            if let movie = movies[base] {
                pairs.append((still: still, movie: movie))
            }
        }
        if pairs.isEmpty, stills.count == 1, movies.count == 1, let still = stills.values.first, let movie = movies.values.first {
            pairs.append((still: still, movie: movie))
        }
        return pairs
    }

    func _00004_save(still: URL, movie: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = true
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, fileURL: still, options: options)
            request.addResource(with: .pairedVideo, fileURL: movie, options: options)
        }
    }
}
