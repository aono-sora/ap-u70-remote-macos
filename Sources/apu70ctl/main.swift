import Foundation
import APU70Core

// AP-U70 コマンドライン操作。設定は --yes を付けたときだけ送る（付けないと送る内容を表示するだけ）。
//   apu70ctl status
//   apu70ctl mute on|off [--yes]       apu70ctl vol <0-79> [--yes]      apu70ctl input usb|aux1-an [--yes]
//   apu70ctl eq <帯域0-6> <dB -6..6> [--yes]   apu70ctl flat [--yes]
//   apu70ctl dsp off|<0-6> [--yes]     apu70ctl liveness <番号0-6> <0-10> [--yes]
//   apu70ctl maxvol <50-90> [--yes --allow-raise]   （本体は90%が上限）
//   音量系は --limit N で安全上限（既定60）を変更できる
var args = Array(CommandLine.arguments.dropFirst())
let yes = args.contains("--yes"); args.removeAll { $0 == "--yes" }
let allowRaise = args.contains("--allow-raise"); args.removeAll { $0 == "--allow-raise" }
var uiVolumeLimit = 60   // --limit N で変更（画面の安全上限と同じ意味。最大音量90%なら72まで）
if let i = args.firstIndex(of: "--limit"), i + 1 < args.count, let n = Int(args[i + 1]), (20...79).contains(n) {
    uiVolumeLimit = n; args.removeSubrange(i...(i + 1))
}

func fail(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(2) }
func pump(_ sec: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: sec)) }
func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }

let transport = HIDTransport()
var state = AmpState()
var connected = false
var lastError: String?
transport.onFrame = { bytes in
    guard let f = Frame.decode(bytes) else { return }
    if let e = f.errorInfo { lastError = String(format: "本体エラー 機能0x%02x コード0x%02x", e.function, e.code); return }
    state.apply(f)
}
transport.onConnection = { ok, text in connected = ok; if !ok { lastError = text } }
transport.start()
var waited = 0.0
while !connected && waited < 3 { pump(0.1); waited += 0.1 }
guard connected else { fail("AP-U70 に接続できません: \(lastError ?? "デバイスなし")") }

func refresh() {
    for f in [UInt8(0x04), 0xF0, FuncID.power, FuncID.input, FuncID.volume, FuncID.mute, FuncID.balance, FuncID.maxVolume, FuncID.eq, FuncID.dspMode] {
        transport.send(Commands.get(f).encode()); pump(0.08)
    }
    for p in 0..<7 { transport.send(Commands.get(FuncID.liveness, arg: UInt8(p)).encode()); pump(0.08) }
    pump(0.2)
}

func printStatus() {
    func d<T>(_ v: T?) -> String { v.map { "\($0)" } ?? "?" }
    print("機種: \(d(state.modelName))  FW: \(d(state.firmware))  電源: \(state.power.map { $0 ? "ON" : "OFF" } ?? "?")")
    let input = state.input.flatMap { AmpInput(code: $0)?.rawValue } ?? state.input.map { String(format: "0x%02x", $0) } ?? "?"
    print("入力: \(input)  音量: \(d(state.volume))  ミュート: \(d(state.mute))  最大音量: \(d(state.maxVolumePercent))%  音量上限(コマンド): \(state.volumeCap(uiLimit: uiVolumeLimit))")
    print("バランス: \(d(state.balance))")
    print("EQ(63/160/400/1k/2.5k/6.3k/16k): \(state.eq.map { $0.map { String(format: "%+d", $0) }.joined(separator: " ") } ?? "?")")
    let prog = state.dspProgram.map { dspProgramNames[$0] } ?? "?"
    print("DSP: \(state.dspOn.map { $0 ? "ON" : "OFF" } ?? "?")  最後のプログラム: \(prog)")
    print("Liveness: " + (0..<7).map { "\(dspProgramNames[$0])=\(state.liveness[$0].map(String.init) ?? "?")" }.joined(separator: " "))
}

func apply(_ label: String, _ frame: Frame?) {
    guard let frame else { fail("\(label): 範囲外です") }
    let bytes = frame.encode()
    guard yes else { print("[送信しません] \(label) → \(hex(bytes))\n（--yes を付けると送ります）"); exit(0) }
    guard transport.send(bytes) else { fail("送信に失敗しました") }
    print("送信: \(label) → \(hex(bytes))")
    pump(0.6)
    let g: Frame = frame.function == FuncID.liveness ? Commands.get(frame.function, arg: frame.data[0]) : Commands.get(frame.function)
    transport.send(g.encode()); pump(0.5)
    if let e = lastError { print(e) }
    printStatus()
}

guard let cmd = args.first else { fail("使い方は Sources/apu70ctl/main.swift の冒頭を参照") }
refresh()
switch cmd {
case "status":
    printStatus()
case "power":
    guard args.count > 1, ["on", "off"].contains(args[1]) else { fail("power on|off") }
    guard yes else { apply("電源 \(args[1])", Commands.power(on: args[1] == "on")); break }
    let before = state.power
    let f = Commands.power(on: args[1] == "on")
    guard transport.send(f.encode()) else { fail("送信に失敗しました") }
    print("送信: 電源 \(args[1]) → \(hex(f.encode()))")
    for t in 0..<14 {   // 約7秒、0.5秒ごとに状態を確認（OFF→ON は約3秒かかる）
        pump(0.5)
        transport.send(Commands.get(FuncID.power).encode()); pump(0.1)
        let tag = state.powerTransition ? "移行中" : state.power.map { $0 ? "ON" : "OFF" } ?? "?"
        print(String(format: "  %.1fs 電源=%@ 接続=%@", Double(t + 1) * 0.6, tag, connected ? "あり" : "なし"))
        if (state.power == (args[1] == "on")) && !state.powerTransition && t >= 2 { break }
    }
    _ = before
case "mute":
    guard args.count > 1, ["on", "off"].contains(args[1]) else { fail("mute on|off") }
    apply("ミュート \(args[1])", Commands.mute(args[1] == "on"))
case "balance":
    guard args.count > 1, let v = Int(args[1]) else { fail("balance <-12..12>（0=中央）") }
    apply("バランス \(v)", Commands.balance(v))
case "vol":
    guard args.count > 1, let n = Int(args[1]) else { fail("vol <0-79>") }
    let cap = state.volumeCap(uiLimit: uiVolumeLimit)
    guard n >= 0, n <= cap else { fail("音量 \(n) は上限 \(cap)（最大音量 \(state.maxVolumePercent.map(String.init) ?? "?")%、安全上限 \(uiVolumeLimit)）を超えます") }
    apply("音量 \(n)", Commands.volume(display: n))
case "slide":   // スライダーと同じ追従動作（50msごと、上げは1回3目盛りまで）で目標まで動かす
    guard args.count > 1, let n = Int(args[1]) else { fail("slide <0-79>") }
    let cap = state.volumeCap(uiLimit: uiVolumeLimit)
    guard n >= 0, n <= cap else { fail("音量 \(n) は上限 \(cap) を超えます") }
    var fol = VolumeFollower(raiseStep: 3)
    fol.setTarget(n, cap: cap, current: state.volume)
    var steps: [Int] = []
    while let v = fol.next(cap: cap) {
        steps.append(v)
        if yes, let f = Commands.volume(display: v) { transport.send(f.encode()) }
        pump(0.05)
    }
    print((yes ? "送信" : "[送信しません]") + " 音量 \(fol.start.map(String.init) ?? "?") → \(n): " + steps.map(String.init).joined(separator: " "))
    if yes { pump(0.3); transport.send(Commands.get(FuncID.volume).encode()); pump(0.4); printStatus() }
case "input":
    guard args.count > 1, let i = AmpInput.allCases.first(where: { $0.rawValue.lowercased() == args[1].lowercased() }) else {
        fail("input " + AmpInput.allCases.map { $0.rawValue.lowercased() }.joined(separator: "|")) }
    apply("入力 \(i.rawValue)", Commands.input(i))
case "eq":
    guard args.count > 2, let b = Int(args[1]), let db = Int(args[2]) else { fail("eq <帯域0-6> <dB -6..6>") }
    apply("EQ \(b)=\(db)dB", Commands.eqBand(b, db: db))
case "eqall":
    let v = args.dropFirst().compactMap { Int($0) }
    guard v.count == 7 else { fail("eqall <7帯域の値 -6..6 をスペース区切りで7個>") }
    apply("EQ全帯域 \(v)", Commands.eqAll(v))
case "flat":
    apply("EQ FLAT", Commands.eqFlat)
case "dsp":
    guard args.count > 1 else { fail("dsp off|<0-6>") }
    apply("DSP \(args[1])", args[1] == "off" ? Commands.dsp(program: nil) : Int(args[1]).flatMap { Commands.dsp(program: $0) })
case "liveness":
    guard args.count > 2, let p = Int(args[1]), let v = Int(args[2]) else { fail("liveness <番号0-6> <0-10>") }
    apply("Liveness[\(p)]=\(v)", Commands.liveness(program: p, value: v))
case "maxvol":
    guard args.count > 1, let v = Int(args[1]) else { fail("maxvol <50-90>（本体は90%が上限）") }
    if v > (state.maxVolumePercent ?? 50) && !allowRaise { fail("最大音量を上げるには --allow-raise も必要です（音が出ていないか確認してから）") }
    apply("最大音量 \(v)%", Commands.maxVolume(percent: v))
default:
    fail("未知のコマンド: \(cmd)")
}
