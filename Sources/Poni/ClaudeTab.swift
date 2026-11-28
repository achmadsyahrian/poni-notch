import AppKit
import SwiftUI

struct ClaudeTabView: View {
    @ObservedObject var sessions: ClaudeSessions
    @ObservedObject var ask: QuickAsk
    @ObservedObject var launcher: ProjectLauncher
    @ObservedObject var mysql: MySQLControl
    var p: Palette
    var onTyping: (Bool) -> Void

    @AppStorage("askModel") private var model = "haiku"
    @State private var input = ""
    @State private var followUp = false
    @State private var copiedCode: Int?
    @FocusState private var focused: Bool

    private let orange = Color(hex: 0xFF9F0A)

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            left.frame(width: 290)
            Rectangle().fill(p.divider).frame(width: 1)
            quickAsk.frame(maxWidth: .infinity)
        }
        .onAppear { mysql.startWatching() }
        .onDisappear {
            mysql.stopWatching()
            onTyping(false)
        }
        .onChange(of: focused) { _, on in onTyping(on) }
    }

    // MARK: Kiri: sesi, project, MySQL

    private var left: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Sesi Claude Code", trailing: sessions.sessions.isEmpty ? nil : "\(sessions.sessions.count)")
            if sessions.sessions.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz").foregroundStyle(p.fg2)
                    Text(sessions.hooksSeen ? "Belum ada sesi aktif" : "Menunggu sesi Claude Code pertama")
                        .font(.system(size: 12))
                        .foregroundStyle(p.fg2)
                }
                .frame(height: 34)
            } else {
                VStack(spacing: 2) {
                    ForEach(sessions.sessions.prefix(3)) { s in
                        sessionRow(s).transition(.blurFade(scale: 0.95, y: -4, radius: 4))
                    }
                }
            }

            Spacer(minLength: 0)

            header("Project", trailing: nil)
            projects

            mysqlRow
        }
    }

    private func header(_ title: String, trailing: String?) -> some View {
        HStack {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(p.fg2)
            Spacer()
            if let trailing { Text(trailing).font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(p.fg2) }
        }
    }

    private func sessionRow(_ s: ClaudeSessions.Session) -> some View {
        HStack(spacing: 10) {
            stateIcon(s.state).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.project).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(s.detail ?? "").font(.system(size: 11)).foregroundStyle(s.state == .ask ? orange : p.fg2).lineLimit(1)
            }
            Spacer(minLength: 4)
            TimelineView(.everyMinute) { _ in
                Text(Self.ago(s.updated)).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(p.fg2)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(s.state == .ask ? orange.opacity(0.14) : p.card)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(s.state == .ask ? orange.opacity(0.5) : .clear, lineWidth: 1))
        )
    }

    @ViewBuilder
    private func stateIcon(_ state: ClaudeSessions.State) -> some View {
        switch state {
        case .working:
            PoniSpinner()
        case .ask:
            Image(systemName: "hand.raised.fill").foregroundStyle(orange)
                .symbolEffect(.pulse, options: .repeating)
        case .waiting:
            Image(systemName: "ellipsis.bubble.fill").foregroundStyle(p.fg2)
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x30D158))
        }
    }

    private var projects: some View {
        let columns = [GridItem(.adaptive(minimum: 84), spacing: 6)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(launcher.paths, id: \.self) { path in
                let done = launcher.launched == path
                Button { launcher.launch(path) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: done ? "checkmark" : "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .contentTransition(.symbolEffect(.replace))
                        Text(launcher.displayName(path)).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(done ? p.segOn : p.card))
                    .foregroundStyle(done ? p.segOnFg : p.fg)
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .help("Buka \(path) di VS Code")
                .contextMenu {
                    Button("Buka di Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
                    Button("Hapus dari favorit", role: .destructive) { launcher.remove(path) }
                }
            }
            Button { launcher.add() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(p.track, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
                    .foregroundStyle(p.fg2)
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .help("Tambah folder project")
        }
    }

    private var mysqlRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "cylinder.split.1x2.fill")
                .font(.system(size: 13))
                .foregroundStyle(mysql.running ? p.fg : p.fg2)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text("MySQL").font(.system(size: 12.5, weight: .semibold))
                HStack(spacing: 5) {
                    Circle().fill(mysql.running ? Color(hex: 0x30D158) : p.fg2).frame(width: 6, height: 6)
                    Text(mysql.busy ? (mysql.running ? "Menghentikan…" : "Menyalakan…")
                         : (mysql.running ? "Berjalan · port \(mysql.port)" : (mysql.canStart ? "Berhenti · hemat RAM" : "Nyalakan sekali lewat DBngin")))
                        .font(.system(size: 11))
                        .foregroundStyle(p.fg2)
                }
            }
            Spacer()
            if mysql.busy {
                ProgressView().controlSize(.small)
            } else {
                PoniSwitch(isOn: Binding(get: { mysql.running }, set: { _ in mysql.toggle() }), tint: p.switchOn)
                    .disabled(!mysql.running && !mysql.canStart)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.card))
    }

    // MARK: Kanan: Quick Ask

    private var quickAsk: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Tanya cepat").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.fg2)
                Spacer()
                Text("\(ask.usage)× hari ini")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(p.fg2)
                    .help("Jumlah pertanyaan hari ini")
                modelPicker
            }

            answerArea
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            inputRow
        }
    }

    private var modelPicker: some View {
        HStack(spacing: 2) {
            ForEach([("haiku", "Haiku"), ("sonnet", "Sonnet")], id: \.0) { value, title in
                let on = model == value
                Button { withAnimation(.spring(duration: 0.3)) { model = value } } label: {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(on ? p.segOn : .clear))
                        .foregroundStyle(on ? p.segOnFg : p.segOffFg)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(2)
        .background(Capsule().fill(p.seg))
        .help("Haiku: cepat & hemat. Sonnet: untuk pertanyaan yang lebih sulit.")
    }

    @ViewBuilder
    private var answerArea: some View {
        switch ask.phase {
        case .idle:
            VStack(alignment: .leading, spacing: 6) {
                Text("Tanya hal singkat tanpa buka terminal.").font(.system(size: 13, weight: .semibold))
                ForEach(["Artisan command untuk bikin migration?", "Regex validasi NIM 10 digit", "Beda git rebase dan merge?"], id: \.self) { hint in
                    Button { input = hint; focused = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold))
                            Text(hint).font(.system(size: 12))
                        }
                        .foregroundStyle(p.fg2)
                    }
                    .buttonStyle(PressStyle(scale: 0.97))
                }
            }
            .transition(.blurFade(scale: 0.98, y: 0, radius: 5))
        case .loading:
            VStack(alignment: .leading, spacing: 8) {
                Text(ask.question).font(.system(size: 12)).foregroundStyle(p.fg2).lineLimit(2)
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(model == "sonnet" ? "Sonnet" : "Haiku") sedang berpikir…").font(.system(size: 12.5, weight: .medium))
                    Button("Batal") { ask.cancel() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.fg2)
                        .buttonStyle(PressStyle())
                }
            }
            .transition(.blurFade(scale: 0.98, y: 0, radius: 5))
        case .answer:
            PoniScroll {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ask.question).font(.system(size: 12)).foregroundStyle(p.fg2).lineLimit(2)
                    ForEach(Array(AnswerSegment.parse(ask.answer).enumerated()), id: \.offset) { index, segment in
                        segmentView(segment, index: index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .transition(.blurFade(scale: 0.98, y: 6, radius: 6))
        case .failed(let message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(orange)
                Text(message).font(.system(size: 12)).foregroundStyle(p.fg2).lineLimit(3)
            }
            .transition(.blurFade(scale: 0.98, y: 0, radius: 5))
        }
    }

    @ViewBuilder
    private func segmentView(_ segment: AnswerSegment, index: Int) -> some View {
        switch segment {
        case .text(let text):
            Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
                .font(.system(size: 13))
                .lineSpacing(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        case .code(let code):
            ZStack(alignment: .topTrailing) {
                PoniScroll(axis: .horizontal) {
                    Text(code)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .padding(.trailing, 40)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.35)))
                .foregroundStyle(Color(hex: 0xE8E8ED))

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    withAnimation(.spring(duration: 0.3)) { copiedCode = index }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { if copiedCode == index { copiedCode = nil } }
                } label: {
                    Image(systemName: copiedCode == index ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 24)
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(copiedCode == index ? Color(hex: 0x30D158) : .white.opacity(0.75))
                }
                .buttonStyle(PressStyle())
                .padding(4)
                .help("Copy kode")
            }
        }
    }

    private var inputRow: some View {
        HStack(spacing: 8) {
            if ask.canFollowUp {
                Button { withAnimation(.spring(duration: 0.3)) { followUp.toggle() } } label: {
                    Image(systemName: followUp ? "arrowshape.turn.up.left.fill" : "arrowshape.turn.up.left")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 28, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(followUp ? p.segOn : p.seg))
                        .foregroundStyle(followUp ? p.segOnFg : p.fg2)
                }
                .buttonStyle(PressStyle())
                .help(followUp ? "Lanjutkan: membawa tanya-jawab terakhir" : "Pertanyaan baru")
                .transition(.blurFade(scale: 0.7, y: 0, radius: 3))
            }
            HStack(spacing: 6) {
                if PreviewMode.active {
                    Text("Tanya Claude…").font(.system(size: 13)).foregroundStyle(p.fg2)
                    Spacer(minLength: 0)
                } else {
                    TextField(followUp && ask.canFollowUp ? "Lanjutkan pertanyaan…" : "Tanya Claude…", text: $input)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($focused)
                        .onSubmit(send)
                        .onExitCommand { focused = false }
                }
                Button(action: pasteClipboard) {
                    Label("Tempel", systemImage: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(Capsule().fill(p.seg))
                        .foregroundStyle(p.fg2)
                }
                .buttonStyle(PressStyle())
                .help("Tempel isi clipboard ke pertanyaan")
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(p.seg))

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(input.isEmpty ? p.seg : p.playBg))
                    .foregroundStyle(input.isEmpty ? p.fg2 : p.playFg)
            }
            .buttonStyle(PressStyle())
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || ask.phase == .loading)
            .keyboardShortcut(.return, modifiers: [])
        }
        .animation(.spring(duration: 0.3), value: ask.canFollowUp)
    }

    /// Tempel isi clipboard. Kalau kolom kosong, langsung dibingkai sebagai pertanyaan "apa artinya".
    private func pasteClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return }
        input = input.isEmpty ? "Apa arti \"\(text)\"?" : input + " " + text
        focused = true
    }

    private func send() {
        let text = input
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        ask.ask(text, model: model, followUp: followUp)
        input = ""
        followUp = false
    }

    private static func ago(_ date: Date) -> String {
        let s = Int(Date().timeIntervalSince(date))
        if s < 60 { return "baru saja" }
        if s < 3600 { return "\(s / 60) mnt" }
        return "\(s / 3600) jam"
    }
}

/// Jawaban dipecah jadi teks dan blok kode (```).
enum AnswerSegment {
    case text(String)
    case code(String)

    static func parse(_ answer: String) -> [AnswerSegment] {
        var out: [AnswerSegment] = []
        let parts = answer.components(separatedBy: "```")
        for (i, part) in parts.enumerated() {
            if i % 2 == 1 {
                var lines = part.components(separatedBy: "\n")
                // Baris pertama setelah ``` adalah nama bahasa (mis. "php"), buang.
                if let first = lines.first, !first.contains(" "), lines.count > 1 { lines.removeFirst() }
                let code = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                if !code.isEmpty { out.append(.code(code)) }
            } else {
                let text = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { out.append(.text(text)) }
            }
        }
        return out
    }
}
