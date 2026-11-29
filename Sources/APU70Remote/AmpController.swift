import Foundation
import SwiftUI
import APU70Core

/// 本体の状態と操作。設定コマンドは「本体へ送信」をオンにしたときだけ実際に送る（既定はオン）。
@MainActor
final class AmpController: ObservableObject {
    static let defaultUIVolumeLimit = 60   // 画面から送れる音量の上限の既定値（表示値）
    /// 画面から送る音量の安全上限。本体の最大音量（上限72＝90%）と別に、ここでも制限する。
    @Published var uiVolumeLimit = AmpController.defaultUIVolumeLimit

    @Published var state = AmpState()
    @Published var connected = false
    @Published var status = "未接続"
    @Published var sendEnabled = true
    @Published var logLines: [String] = []

    private let transport = HIDTransport()
    private var queue: [Frame] = []        // 取得要求のキュー（応答を待たずに一定間隔で送る）
    private var pumping = false

    var volumeCap: Int { state.volumeCap(uiLimit: uiVolumeLimit) }
    /// スタンバイ中は電源以外の操作ができない（SDK仕様）
    var controlsEnabled: Bool { connected && state.power != false && !state.powerTransition }

    // 音量スライダー: ドラッグ中の値を 50ms ごとに追従して送る（ロジックは Core の VolumeFollower）
    private var follower = VolumeFollower(raiseStep: 3)
    private var volumeTask: Task<Void, Never>?
    private var volumeDragging = false

    init() {
        transport.onFrame = { [weak self] bytes in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(bytes) } }
        }
        transport.onConnection = { [weak self] ok, text in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.connected = ok
                    self.fileLog("接続イベント ok=\(ok) \(text)")
                    self.status = ok ? "接続中: \(text)" : text
                    if ok { self.refreshAll() }
                }
            }
        }
        transport.start()
    }

    // MARK: 受信
    private func handle(_ bytes: [UInt8]) {
        fileLog("受信 \(hex(bytes))")
        guard let f = Frame.decode(bytes) else { return }
        if let e = f.errorInfo {
            log(String(format: "本体エラー 機能0x%02x コード0x%02x", e.function, e.code))
            return
        }
        if f.type == Frame.Kind.notify { log("通知 " + hex(bytes)) }
        state.apply(f)
    }

    // MARK: 取得
    func refreshAll() {
        let ids: [UInt8] = [0x04, 0xF0, FuncID.power, FuncID.input, FuncID.volume, FuncID.mute, FuncID.balance,
                            FuncID.maxVolume, FuncID.eq, FuncID.dspMode]
        queue = ids.map { Commands.get($0) } + (0..<7).map { Commands.get(FuncID.liveness, arg: UInt8($0)) }
        pump()
    }

    private func pump() {
        guard !pumping else { return }
        pumping = true
        Task { @MainActor in
            while !queue.isEmpty {
                let f = queue.removeFirst()
                let ok = transport.send(f.encode())
                fileLog("送信 \(hex(f.encode())) → \(ok)")
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            pumping = false
        }
    }

    // MARK: 設定
    private func sendSet(_ label: String, _ frame: Frame?) {
        guard let frame else { log("\(label): 範囲外のため送信しません"); return }
        let hexText = hex(frame.encode())
        guard sendEnabled else { log("\(label) → \(hexText) [送信しない設定]"); return }
        guard connected else { log("\(label): 未接続"); return }
        let ok = transport.send(frame.encode())
        log("\(label) → \(hexText)" + (ok ? "" : " [送信失敗]"))
        // 応答(0xC0)で状態は更新される。念のため少し後に取得して確認する。
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            if frame.function == FuncID.liveness, let p = frame.data.first {
                queue.append(Commands.get(frame.function, arg: p))
            } else {
                queue.append(Commands.get(frame.function))
            }
            pump()
        }
    }

    /// スライダー操作中に値が変わるたびに呼ぶ。実際の送信は一定間隔で目標値へ追従する。
    func volumeDragged(_ n: Int) {
        volumeDragging = true
        follower.setTarget(n, cap: volumeCap, current: state.volume)
        guard volumeTask == nil else { return }
        volumeTask = Task { @MainActor in
            while let v = follower.next(cap: volumeCap) {
                if sendEnabled && connected, let f = Commands.volume(display: v) { transport.send(f.encode()) }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            volumeTask = nil
            if !volumeDragging { finishVolume() }
        }
    }

    /// ドラッグ終了。追従が終わったら結果をログに残し、実際の値を取得して確認する。
    func volumeDragEnded() {
        volumeDragging = false
        if volumeTask == nil { finishVolume() }
    }

    private func finishVolume() {
        defer { follower.reset() }
        guard let target = follower.target else { return }
        let from = follower.start.map(String.init) ?? "?"
        if sendEnabled && connected {
            log("音量 \(from) → \(target)")
            queue.append(Commands.get(FuncID.volume)); pump()
        } else {
            log("音量 \(from) → \(target) [送信しない設定]")
        }
    }

    func setVolume(_ n: Int) {
        guard n >= 0, n <= volumeCap else {
            log("音量 \(n) は上限 \(volumeCap)（最大音量\(state.maxVolumePercent.map(String.init) ?? "?")%）を超えるため送信しません")
            return
        }
        sendSet("音量=\(n)", Commands.volume(display: n))
    }

    /// 電源。OFF→ON の移行は約3〜4秒かかるので、ONになるまで状態を確認し、そのあと全項目を取得し直す。
    func setPower(_ on: Bool) {
        sendSet("電源=\(on ? "ON" : "OFF")", Commands.power(on: on))
        guard sendEnabled, connected else { return }
        Task { @MainActor in
            for _ in 0..<24 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                transport.send(Commands.get(FuncID.power).encode())
                try? await Task.sleep(nanoseconds: 100_000_000)
                if state.power == on && !state.powerTransition { break }
            }
            refreshAll()
        }
    }
    func setMute(_ on: Bool) { sendSet("ミュート=\(on)", Commands.mute(on)) }
    func setInput(_ i: AmpInput) { sendSet("入力=\(i.rawValue)", Commands.input(i)) }
    func setMaxVolume(_ percent: Int) { sendSet("最大音量=\(percent)%", Commands.maxVolume(percent: percent)) }
    func setEQ(band: Int, db: Int) { sendSet("EQ \(eqBandLabels[band])Hz=\(db)dB", Commands.eqBand(band, db: db)) }
    func setBalance(_ v: Int) { sendSet("バランス=\(v)", Commands.balance(v)) }
    func eqFlat() { sendSet("EQ FLAT", Commands.eqFlat) }

    // MARK: EQ ユーザープリセット（アプリ内だけで保持。本体とは同期しない）
    static let eqPresetCount = 3
    @Published var eqPresets: [[Int]?] = AmpController.loadEQPresets()

    private static func loadEQPresets() -> [[Int]?] {
        let saved = UserDefaults.standard.array(forKey: "eqPresets") as? [[Int]] ?? []
        return (0..<eqPresetCount).map { i in
            i < saved.count && saved[i].count == 7 && saved[i].allSatisfy({ (-6...6).contains($0) }) ? saved[i] : nil
        }
    }
    func saveEQPreset(_ i: Int, values: [Int]) {
        guard eqPresets.indices.contains(i), values.count == 7, values.allSatisfy({ (-6...6).contains($0) }) else { return }
        eqPresets[i] = values
        UserDefaults.standard.set(eqPresets.map { $0 ?? [] }, forKey: "eqPresets")
        log("EQプリセット\(i + 1)を登録 \(values)")
    }
    /// 登録済みなら本体へ設定し、設定した値を返す。
    @discardableResult
    func applyEQPreset(_ i: Int) -> [Int]? {
        guard eqPresets.indices.contains(i), let v = eqPresets[i] else { return nil }
        sendSet("EQプリセット\(i + 1)", Commands.eqAll(v))
        return v
    }
    func setDSP(_ program: Int?) {
        sendSet("DSP=\(program.map { dspProgramNames[$0] } ?? "OFF")", Commands.dsp(program: program))
    }
    func setLiveness(program: Int, value: Int) {
        sendSet("Liveness[\(dspProgramNames[program])]=\(value)", Commands.liveness(program: program, value: value))
    }

    // MARK: ログ
    private func log(_ s: String) {
        let t = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logLines = Array((logLines + ["\(t)  \(s)"]).suffix(200))
        fileLog(s)
    }
    /// 調査用に ~/Library/Logs/AP-U70-Remote.log へ追記する。
    private func fileLog(_ s: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AP-U70-Remote.log")
        let line = "\(Date())  \(s)\n"
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }
    private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }
}
