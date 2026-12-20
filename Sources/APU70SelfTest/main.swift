import Foundation
import APU70Core

// プロトコル層の出力を、期待するバイト列（主に実機との通信で確認したもの）と照合する。
var failures = 0
var count = 0

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }
func bytes(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } }
func check(_ cond: Bool, _ name: String) {
    count += 1
    if !cond { failures += 1; print("FAIL: \(name)") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ name: String) {
    count += 1
    if a != b { failures += 1; print("FAIL: \(name)\n   実際: \(a)\n   期待: \(b)") }
}

// --- 送信フレーム ---
eq(hex(Commands.mute(true).encode()), "02 00 14 01 01 00 00 00 00 00 00 00 00 00 00 e7", "mute on")
eq(hex(Commands.mute(false).encode()), "02 00 14 01 00 00 00 00 00 00 00 00 00 00 00 e8", "mute off")
eq(hex(Commands.volume(display: 57)!.encode()), "02 00 11 05 00 e9 00 16 ff 00 00 00 00 00 00 e9", "volume 57")
eq(hex(Commands.volume(display: 30)!.encode()), "02 00 11 05 00 ce 00 31 ff 00 00 00 00 00 00 e9", "volume 30")
eq(hex(Commands.maxVolume(percent: 75)!.encode()), "02 00 19 02 4b b4 00 00 00 00 00 00 00 00 00 e3", "maxvol 75")
eq(hex(Commands.eqBand(1, db: 2)!.encode()), "02 00 3c 08 02 80 02 80 80 80 80 80 00 00 00 b5", "eq 160Hz +2")
eq(hex(Commands.eqAll([5, 4, 1, 1, 2, 4, 5])!.encode()), "02 00 3c 08 7f 05 04 01 01 02 04 05 00 00 00 24", "eq all (実機で確認)")
check(Commands.eqAll([0, 0, 0, 0, 0, 0]) == nil && Commands.eqAll([7, 0, 0, 0, 0, 0, 0]) == nil, "eq all 範囲外/個数違い")
eq(hex(Commands.balance(-1)!.encode()), "02 00 12 01 ff 00 00 00 00 00 00 00 00 00 00 eb", "balance 左1 = 本体値-1 (実機で確認)")
eq(hex(Commands.balance(1)!.encode()), "02 00 12 01 01 00 00 00 00 00 00 00 00 00 00 e9", "balance 右1 = 本体値+1 (実機で確認)")
check(Commands.balance(13) == nil && Commands.balance(-13) == nil, "balance 範囲外")
eq(hex(Commands.eqFlat.encode()), "02 00 3c 08 7f 00 00 00 00 00 00 00 00 00 00 3a", "eq flat")
eq(hex(Commands.dsp(program: nil)!.encode()), "02 00 31 02 00 0f 00 00 00 00 00 00 00 00 00 bb", "dsp off")
eq(hex(Commands.liveness(program: 1, value: 4)!.encode()), "02 00 34 02 01 04 00 00 00 00 00 00 00 00 00 c2", "liveness jazz 4")
eq(hex(Commands.get(0x14).encode()), "22 00 14 00 00 00 00 00 00 00 00 00 00 00 00 c9", "get mute")

eq(hex(Commands.power(on: true).encode()), "02 00 01 02 10 ef 00 00 00 00 00 00 00 00 00 fb", "power on")
eq(hex(Commands.power(on: false).encode()), "02 00 01 02 00 ff 00 00 00 00 00 00 00 00 00 fb", "power off")
var ps = AmpState()
ps.apply(Frame(type: Frame.Kind.notify, function: FuncID.power, data: [0x0F, 0xF0]))
check(ps.power == false && ps.powerTransition, "power transition")
ps.apply(Frame(type: Frame.Kind.notify, function: FuncID.power, data: [0x10, 0xEF]))
check(ps.power == true && !ps.powerTransition, "power on notify")

// --- 範囲外は送らない ---
check(Commands.volume(display: 80) == nil && Commands.volume(display: -1) == nil, "volume range")
check(Commands.maxVolume(percent: 49) == nil && Commands.maxVolume(percent: 91) == nil && Commands.maxVolume(percent: 90) != nil, "maxvol range")
check(Commands.eqBand(7, db: 0) == nil && Commands.eqBand(0, db: 7) == nil, "eq range")
check(Commands.dsp(program: 7) == nil && Commands.liveness(program: 0, value: 11) == nil, "dsp/liveness range")

// --- 受信 ---
var bad = bytes("e0 00 11 05 00 d8 00 27 ff 00 00 00 00 00 00 0b")
check(Frame.decode(bad) != nil, "decode ok")
bad[15] ^= 1
check(Frame.decode(bad) == nil, "decode rejects bad checksum")

var s = AmpState()
for line in ["e0 00 11 05 00 e9 00 16 ff 00 00 00 00 00 00 0b",   // 音量57
             "e0 00 14 02 00 00 00 00 00 00 00 00 00 00 00 09",   // ミュート解除
             "e0 00 19 02 32 cd 00 00 00 00 00 00 00 00 00 05",   // 最大音量50%
             "e0 00 01 0a 10 ef 01 00 01 bf 00 ff 01 00 00 54",   // 電源ON
             "e0 00 3c 08 ff 00 00 00 00 00 00 00 00 00 00 dc",   // EQ全0
             "e0 00 31 05 00 06 0f 00 ff 00 00 00 00 00 00 d5"] { // DSPオフ, 番号6
    if let f = Frame.decode(bytes(line)) { s.apply(f) } else { check(false, "チェックサム不一致: \(line)") }
}
eq(s.volume, 57, "state volume"); eq(s.mute, false, "state mute"); eq(s.maxVolumePercent, 50, "state maxvol")
eq(s.power, true, "state power"); eq(s.eq ?? [], [0, 0, 0, 0, 0, 0, 0], "state eq")
eq(s.dspOn, false, "state dsp on"); eq(s.dspProgram, 6, "state dsp prog")
eq(s.volumeCap(uiLimit: 60), 40, "volume cap at 50%")
var vdd = AmpState()
vdd.apply(Frame(type: Frame.Kind.setResponse, function: FuncID.dspMode, data: [0x01, 0x16, 0x0F, 0x01, 0x01]))
eq(vdd.dspProgram, 6, "state dsp VDD (0x16)")
var s2 = s; s2.maxVolumePercent = 75
eq(s2.volumeCap(uiLimit: 60), 60, "volume cap at 75% (ui limit 60)")
check(AmpState().volumeCap(uiLimit: 60) == 40, "volume cap unknown→安全側")
var s3 = s; s3.maxVolumePercent = 90
eq(s3.volumeCap(uiLimit: 79), 72, "volume cap at 90% = 72")
eq(s3.volumeCap(uiLimit: 60), 60, "volume cap: 画面上限が優先")

// 通知
s.apply(Frame.decode(bytes("80 00 11 05 00 ea 00 15 ff 00 00 00 00 00 00 6b"))!)
eq(s.volume, 58, "notify volume 58")
s.apply(Frame.decode(bytes("80 00 14 02 01 00 00 00 00 00 00 00 00 00 00 68"))!)
eq(s.mute, true, "notify mute")
s.apply(Frame.decode(bytes("80 00 10 03 11 01 01 00 00 00 00 00 00 00 00 59"))!)
eq(s.input, AmpInput.aux1Analog.code, "notify input AUX1-AN")

// エラー応答
let e = Frame.decode(bytes("e0 00 00 02 21 04 00 00 00 00 00 00 00 00 00 f8"))!
check(e.errorInfo?.function == 0x21 && e.errorInfo?.code == 0x04, "error frame")

// ラウンドトリップ
for band in 0...6 { for db in -6...6 {
    let f = Commands.eqBand(band, db: db)!
    check(Frame.decode(f.encode()) == f, "roundtrip eq \(band) \(db)")
} }

// --- 音量スライダーの追従 ---
do {
    var f = VolumeFollower(raiseStep: 3)
    f.setTarget(40, cap: 40, current: 20)
    var seq: [Int] = []
    while let v = f.next(cap: 40) { seq.append(v) }
    eq(seq, [23, 26, 29, 32, 35, 38, 40], "follower: 上げは3目盛りずつ")
    check(f.isIdle, "follower idle")
    f.setTarget(10, cap: 40, current: 20)
    eq(f.next(cap: 40), 10, "follower: 下げは直接")
    f.setTarget(99, cap: 40, current: 20)
    var top = 0; while let v = f.next(cap: 40) { top = max(top, v) }
    eq(top, 40, "follower: 上限(cap)を超えない")
    // ドラッグ中に上限が下がっても超えない
    var g = VolumeFollower(raiseStep: 3)
    g.setTarget(30, cap: 40, current: 10)
    _ = g.next(cap: 40)
    let after = g.next(cap: 12)
    check((after ?? 0) <= 12, "follower: 途中でcapが下がっても超えない")
    // 目標が0のとき
    var z = VolumeFollower(); z.setTarget(0, cap: 40, current: 5)
    eq(z.next(cap: 40), 0, "follower: 0へ")
    eq(z.next(cap: 40), nil, "follower: 到達後は nil")
    // 負の入力は0に切り詰め
    var n = VolumeFollower(); n.setTarget(-5, cap: 40, current: 3)
    eq(n.next(cap: 40), 0, "follower: 負は0")
}

print(failures == 0 ? "OK: \(count) 件すべて通過" : "NG: \(failures)/\(count) 件失敗")
exit(failures == 0 ? 0 : 1)
