import AppKit
import SwiftUI

enum PoniPaths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("app.poni.Poni", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func folder(_ name: String) -> URL {
        let dir = support.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Skrip hook disalin dari bundle ke lokasi tetap supaya hooks tetap valid walau app dipindah.
    static func installHookScript() {
        guard let source = Bundle.main.url(forResource: "poni-hook", withExtension: "sh") else { return }
        let target = support.appendingPathComponent("poni-hook.sh")
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.copyItem(at: source, to: target)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
    }
}

// MARK: - Sesi Claude Code (dari hooks)

final class ClaudeSessions: ObservableObject {
    enum State: Equatable { case working, ask, waiting, done }

    struct Session: Identifiable, Equatable {
        let id: String
        var project: String
        var state: State
        var detail: String?
        var updated: Date
        var workingSince: Date?
    }

    @Published private(set) var sessions: [Session] = []
    /// Dipanggil saat sesi butuh izin, atau selesai setelah bekerja cukup lama.
    var onAttention: ((Session) -> Void)?

    private let dir = PoniPaths.folder("claude")
    private var source: DispatchSourceFileSystemObject?
    private var all: [String: Session] = [:]
    private var pruneTimer: Timer?

    var needsAttention: Bool { sessions.contains { $0.state == .ask } }
    var hooksSeen: Bool { UserDefaults.standard.bool(forKey: "claudeHooksSeen") }

    func start() {
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in self?.scan() }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
        scan()
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.prune() }
    }

    private func scan() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            defer { try? FileManager.default.removeItem(at: file) }
            guard let data = try? Data(contentsOf: file),
                  let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let state = event["state"] as? String,
                  let input = event["input"] as? [String: Any],
                  let id = input["session_id"] as? String else { continue }
            apply(state, input: input, id: id, at: Date(timeIntervalSince1970: event["at"] as? Double ?? Date().timeIntervalSince1970))
        }
        publish()
    }

    private func apply(_ kind: String, input: [String: Any], id: String, at: Date) {
        UserDefaults.standard.set(true, forKey: "claudeHooksSeen")
        if kind == "end" { all.removeValue(forKey: id); return }

        let cwd = input["cwd"] as? String ?? ""
        let project = cwd.isEmpty ? "Claude" : (cwd as NSString).lastPathComponent
        var s = all[id] ?? Session(id: id, project: project, state: .working, detail: nil, updated: at, workingSince: nil)
        let before = s.state
        s.project = project
        s.updated = at

        switch kind {
        case "working":
            s.state = .working
            if before != .working || s.workingSince == nil { s.workingSince = at }
            s.detail = (input["tool_name"] as? String).map { L("Menjalankan \($0)", "Running \($0)") } ?? L("Sedang bekerja", "Working")
        case "notify":
            let message = input["message"] as? String ?? ""
            if message.lowercased().contains("permission") {
                s.state = .ask
                let tool = message.components(separatedBy: " use ").last.map { $0.trimmingCharacters(in: .punctuationCharacters) }
                s.detail = tool.map { L("Minta izin: \($0)", "Needs permission: \($0)") } ?? L("Butuh izin kamu", "Needs your permission")
            } else {
                s.state = .waiting
                s.detail = L("Menunggu balasanmu", "Waiting for your reply")
            }
        case "done":
            s.state = .done
            s.detail = L("Selesai", "Done")
        default:
            return
        }
        all[id] = s

        if s.state == .ask && before != .ask {
            onAttention?(s)
        } else if s.state == .done && before == .working,
                  let since = s.workingSince, at.timeIntervalSince(since) >= 20 {
            onAttention?(s)
        }
        if s.state != .working { s.workingSince = nil; all[id] = s }
    }

    #if DEBUG
    func preview(_ list: [Session]) { sessions = list }
    #endif

    private func prune() {
        let now = Date()
        all = all.filter { _, s in
            let age = now.timeIntervalSince(s.updated)
            return s.state == .done || s.state == .waiting ? age < 30 * 60 : age < 2 * 3600
        }
        publish()
    }

    private func publish() {
        let rank: (State) -> Int = { [.ask: 0, .working: 1, .waiting: 2, .done: 3][$0] ?? 4 }
        let list = all.values.sorted { (rank($0.state), -$0.updated.timeIntervalSince1970) < (rank($1.state), -$1.updated.timeIntervalSince1970) }
        withAnimation(.spring(duration: 0.4, bounce: 0.2)) { sessions = list }
    }
}

// MARK: - Quick Ask

final class QuickAsk: ObservableObject {
    enum Phase: Equatable { case idle, loading, answer, failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var question = ""
    @Published private(set) var answer = ""
    @Published private(set) var usage = 0

    private var process: Process?
    private var timeout: DispatchWorkItem?

    static let systemPrompt = """
    You are a concise assistant shown in a developer's MacBook notch. Always answer in the same language as \
    the question. Be very brief: at most 4 sentences, or one code block with a one-sentence explanation. \
    No preamble, no headings, no long lists.
    """

    static var claudePath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(home)/.claude/local/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    init() { usage = Self.todayCount() }

    var canFollowUp: Bool { phase == .answer && !answer.isEmpty }

    func ask(_ text: String, model: String, followUp: Bool) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, phase != .loading else { return }
        guard let claude = Self.claudePath else {
            phase = .failed(L("Claude Code CLI tidak ditemukan.", "Claude Code CLI not found."))
            return
        }
        // Lanjutan hanya membawa satu tanya-jawab terakhir supaya kuota tidak membengkak.
        let prompt = followUp && canFollowUp
            ? "Previous exchange:\nQ: \(question)\nA: \(answer)\n\nFollow-up question: \(q)"
            : q

        let p = Process()
        p.executableURL = URL(fileURLWithPath: claude)
        p.arguments = ["-p", prompt, "--model", model, "--append-system-prompt", Self.systemPrompt,
                       "--tools", "", "--setting-sources", "", "--strict-mcp-config", "--output-format", "text"]
        p.currentDirectoryURL = PoniPaths.folder("ask")
        var env = ProcessInfo.processInfo.environment
        env["PONI_QUICK_ASK"] = "1"
        p.environment = env
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        p.standardInput = FileHandle.nullDevice

        withAnimation(.spring(duration: 0.4)) {
            question = q
            answer = ""
            phase = .loading
        }
        usage = Self.bumpToday()

        p.terminationHandler = { [weak self] proc in
            let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let problem = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            DispatchQueue.main.async {
                guard let self, self.process === proc else { return }
                self.timeout?.cancel()
                self.process = nil
                withAnimation(.spring(duration: 0.45, bounce: 0.15)) {
                    if proc.terminationStatus == 0 && !text.isEmpty {
                        self.answer = text
                        self.phase = .answer
                    } else if proc.terminationReason == .uncaughtSignal {
                        self.phase = .failed(L("Dibatalkan.", "Cancelled."))
                    } else {
                        let line = problem.split(separator: "\n").last.map(String.init) ?? L("Tidak ada jawaban.", "No answer.")
                        self.phase = .failed(line.isEmpty ? L("Tidak ada jawaban.", "No answer.") : line)
                    }
                }
            }
        }
        do {
            try p.run()
            process = p
            let work = DispatchWorkItem { [weak p] in p?.terminate() }
            timeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 60, execute: work)
        } catch {
            phase = .failed(L("Gagal menjalankan Claude.", "Couldn't run Claude."))
        }
    }

    func cancel() { process?.terminate() }

    #if DEBUG
    func preview(question: String, answer: String, usage: Int) {
        self.question = question
        self.answer = answer
        self.usage = usage
        phase = .answer
    }
    #endif

    func reset() {
        cancel()
        withAnimation(.spring(duration: 0.35)) { phase = .idle; question = ""; answer = "" }
    }

    private static func todayKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private static func todayCount() -> Int {
        UserDefaults.standard.string(forKey: "askDate") == todayKey() ? UserDefaults.standard.integer(forKey: "askCount") : 0
    }

    private static func bumpToday() -> Int {
        let n = todayCount() + 1
        UserDefaults.standard.set(todayKey(), forKey: "askDate")
        UserDefaults.standard.set(n, forKey: "askCount")
        return n
    }
}

// MARK: - Launcher project

final class ProjectLauncher: ObservableObject {
    @Published private(set) var paths: [String]
    @Published private(set) var launched: String?

    private let key = "favProjects"

    init() {
        paths = UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    /// Nama chip: nama folder tanpa akhiran yang sama di semua favorit
    /// (mis. "shop-api-acme" dan "blog-acme" jadi "shop-api" dan "blog").
    func displayName(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        guard let suffix = commonSuffix, name.count > suffix.count else { return name }
        return String(name.dropLast(suffix.count))
    }

    private var commonSuffix: String? { Self.commonSuffix(paths.map { ($0 as NSString).lastPathComponent }) }

    static func commonSuffix(_ names: [String]) -> String? {
        guard names.count >= 2, var suffix = names.first else { return nil }
        for name in names.dropFirst() {
            while !name.hasSuffix(suffix) { suffix.removeFirst() }
        }
        // Hanya potong di batas kata ("-" atau "_"), dan sisakan nama yang masih bermakna.
        guard let cut = suffix.firstIndex(where: { $0 == "-" || $0 == "_" }) else { return nil }
        let clean = String(suffix[cut...])
        return clean.count >= 3 ? clean : nil
    }

    /// Buka folder project di VS Code (kalau VS Code tidak ada, dibuka di Finder).
    func launch(_ path: String) {
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if let code = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode") {
            NSWorkspace.shared.open([folder], withApplicationAt: code, configuration: config)
        } else {
            NSWorkspace.shared.open(folder)
        }
        withAnimation(.spring(duration: 0.3)) { launched = path }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) { if self?.launched == path { self?.launched = nil } }
        }
    }

    func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L("Tambahkan", "Add")
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Herd")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        let new = panel.urls.map(\.path).filter { !paths.contains($0) }
        paths.append(contentsOf: new)
        save()
    }

    func remove(_ path: String) {
        paths.removeAll { $0 == path }
        save()
    }

    private func save() { UserDefaults.standard.set(paths, forKey: key) }

    #if DEBUG
    func preview(_ paths: [String]) { self.paths = paths }
    #endif
}

// MARK: - MySQL (DBngin)

/// Menghentikan / menyalakan mysqld milik DBngin. Perintah lengkapnya direkam saat mysqld sedang jalan,
/// lalu dipakai lagi untuk menyalakannya kembali dengan data yang sama.
final class MySQLControl: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var busy = false

    private let key = "mysqlArgs"
    private var timer: Timer?

    var savedArgs: [String]? { UserDefaults.standard.stringArray(forKey: key) }
    var canStart: Bool { savedArgs != nil }
    var port: String {
        savedArgs?.first { $0.hasPrefix("--port=") }.map { String($0.dropFirst(7)) } ?? "3306"
    }

    #if DEBUG
    func preview(running: Bool) { self.running = running }
    #endif

    func startWatching() {
        #if DEBUG
        if PreviewMode.active { return }
        #endif
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        let pid = Self.pid()
        if let pid, let args = Self.args(of: pid), !args.isEmpty {
            UserDefaults.standard.set(args.filter { !$0.hasPrefix("--user=") }, forKey: key)
        }
        if running != (pid != nil) {
            withAnimation(.spring(duration: 0.35)) { running = pid != nil }
        }
    }

    func toggle() {
        guard !busy, let args = savedArgs, let binary = args.first else { return }
        busy = true
        let bin = (binary as NSString).deletingLastPathComponent
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            if self.running {
                let socket = args.first { $0.hasPrefix("--socket=") }.map { String($0.dropFirst(9)) } ?? "/tmp/mysql_3306.sock"
                Self.run(bin + "/mysqladmin", ["-uroot", "-S", socket, "shutdown"], wait: true)
            } else {
                Self.run(binary, Array(args.dropFirst()), wait: false)
            }
            // Tunggu sampai statusnya benar-benar berubah (maks ±10 detik).
            let target = !self.running
            for _ in 0..<40 {
                if (Self.pid() != nil) == target { break }
                usleep(250_000)
            }
            DispatchQueue.main.async {
                self.busy = false
                self.refresh()
            }
        }
    }

    private static func run(_ path: String, _ args: [String], wait: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        try? p.run()
        if wait { p.waitUntilExit() }
    }

    static func pid() -> pid_t? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-x", "mysqld"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(separator: "\n").first.flatMap { pid_t($0) }
    }

    /// argv persis dari kernel (KERN_PROCARGS2), aman untuk path yang mengandung spasi.
    static func args(of pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        let argc = buffer.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        var i = MemoryLayout<Int32>.size
        while i < size && buffer[i] != 0 { i += 1 }
        while i < size && buffer[i] == 0 { i += 1 }
        var args: [String] = []
        var start = i
        while args.count < argc && i < size {
            if buffer[i] == 0 {
                args.append(String(decoding: buffer[start..<i], as: UTF8.self))
                start = i + 1
            }
            i += 1
        }
        return args
    }
}
