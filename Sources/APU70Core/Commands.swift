import Foundation

public enum FuncID {
    public static let power: UInt8 = 0x01
    public static let input: UInt8 = 0x10
    public static let balance: UInt8 = 0x12
    public static let volume: UInt8 = 0x11
    public static let mute: UInt8 = 0x14
    public static let maxVolume: UInt8 = 0x19
    public static let dspMode: UInt8 = 0x31
    public static let liveness: UInt8 = 0x34
    public static let eq: UInt8 = 0x3C
}

public enum AmpInput: String, CaseIterable, Identifiable {
    // 宣言の順が画面の並び順になる
    case usb = "USB", pcDigital = "PC-DG", pcAnalog = "PC-AN", aux1Digital = "AUX1-DG", aux1Analog = "AUX1-AN", aux2 = "AUX2"
    public var id: String { rawValue }
    public var code: UInt8 {
        switch self {
        case .usb: return 0x00
        case .aux1Analog: return 0x11
        case .pcDigital: return 0x01
        case .pcAnalog: return 0x02
        case .aux1Digital: return 0x10
        case .aux2: return 0x20
        }
    }
    public init?(code: UInt8) {
        guard let v = AmpInput.allCases.first(where: { $0.code == code }) else { return nil }
        self = v
    }
}

public let dspProgramNames = ["HALL", "JAZZ", "CHURCH", "GAME", "MOVIE", "LIVE", "VDD"]  // 番号0〜6の順（実機で確認）
public let eqBandLabels = ["63", "160", "400", "1k", "2.5k", "6.3k", "16k"]

/// 設定/取得フレームの組み立て。値が範囲外なら nil（送らない）。
public enum Commands {
    public static func get(_ function: UInt8, arg: UInt8? = nil) -> Frame {
        Frame(type: Frame.Kind.get, function: function, data: arg.map { [$0] } ?? [])
    }

    /// 電源。ON=0x10 / OFF=0x00（SDK定数）、データ=[v, ~v]。OFF→ONの移行は約3秒（途中は 0x0F）
    public static func power(on: Bool) -> Frame {
        let v: UInt8 = on ? 0x10 : 0x00
        return Frame(type: Frame.Kind.set, function: FuncID.power, data: [v, ~v])
    }

    /// 音量（表示値 0...79）: data=[0, a, 0, ~a, 0xFF], a = 表示値-80（符号付き8bit）
    public static func volume(display n: Int) -> Frame? {
        guard (0...79).contains(n) else { return nil }
        let a = UInt8(bitPattern: Int8(n - 80))
        return Frame(type: Frame.Kind.set, function: FuncID.volume, data: [0, a, 0, ~a, 0xFF])
    }

    public static func mute(_ on: Bool) -> Frame {
        Frame(type: Frame.Kind.set, function: FuncID.mute, data: [on ? 1 : 0])
    }

    public static func input(_ i: AmpInput) -> Frame {
        Frame(type: Frame.Kind.set, function: FuncID.input, data: [i.code])
    }

    /// 本体が受け付ける最大音量の上限（実機: 91〜100を送っても90%で止まる。SDK表記の50〜100とは異なる）
    public static let maxVolumeRange = 50...90

    /// 最大音量 50...90 (%)
    public static func maxVolume(percent v: Int) -> Frame? {
        guard maxVolumeRange.contains(v) else { return nil }
        return Frame(type: Frame.Kind.set, function: FuncID.maxVolume, data: [UInt8(v), ~UInt8(v)])
    }

    /// EQ 1帯域（band 0...6, -6...+6 dB）。他の帯域は 0x80（無変更）
    public static func eqBand(_ band: Int, db: Int) -> Frame? {
        guard (0...6).contains(band), (-6...6).contains(db) else { return nil }
        var d = [UInt8](repeating: 0x80, count: 8)
        d[0] = UInt8(1 << band)
        d[1 + band] = UInt8(bitPattern: Int8(db))
        return Frame(type: Frame.Kind.set, function: FuncID.eq, data: d)
    }

    /// 7帯域をまとめて設定（各 -6...6 dB）。マスク0x7F＝全帯域。FLAT と同じ形式で、値だけが0以外になる。
    public static func eqAll(_ dbs: [Int]) -> Frame? {
        guard dbs.count == 7, dbs.allSatisfy({ (-6...6).contains($0) }) else { return nil }
        return Frame(type: Frame.Kind.set, function: FuncID.eq,
                     data: [0x7F] + dbs.map { UInt8(bitPattern: Int8($0)) })
    }

    /// 左右バランスの範囲。0 が中央、負が左寄り、正が右寄り。
    public static let balanceRange = -12...12

    /// 左右バランス。データは符号付き1バイト。本体の値も 負=左寄り、正=右寄り（耳で確認）なので、そのまま送る。
    public static func balance(_ v: Int) -> Frame? {
        guard balanceRange.contains(v) else { return nil }
        return Frame(type: Frame.Kind.set, function: FuncID.balance, data: [UInt8(bitPattern: Int8(v))])
    }

    public static var eqFlat: Frame {
        Frame(type: Frame.Kind.set, function: FuncID.eq, data: [0x7F] + [UInt8](repeating: 0, count: 7))
    }

    /// DSPプログラム選択（0...6）。nil で DSP オフ
    public static func dsp(program: Int?) -> Frame? {
        guard let p = program else {
            return Frame(type: Frame.Kind.set, function: FuncID.dspMode, data: [0, 0x0F])
        }
        guard (0...6).contains(p) else { return nil }
        return Frame(type: Frame.Kind.set, function: FuncID.dspMode, data: [1, UInt8(p)])
    }

    /// Liveness 0...10（HALL/JAZZ のみ有効）
    public static func liveness(program: Int, value: Int) -> Frame? {
        guard (0...6).contains(program), (0...10).contains(value) else { return nil }
        return Frame(type: Frame.Kind.set, function: FuncID.liveness, data: [UInt8(program), UInt8(value)])
    }
}
