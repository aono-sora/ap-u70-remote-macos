import Foundation

/// 本体の状態。取得応答(0xE0)・設定応答(0xC0)・通知(0x80) のいずれからも更新できる。
public struct AmpState: Equatable {
    public var power: Bool?
    public var powerTransition = false   // OFF→ON 移行中(0x0F)
    public var volume: Int?          // 表示値 = 80 + a
    public var mute: Bool?
    public var balance: Int?          // 左右バランス -12...12（0=中央、負=左、正=右）
    public var input: UInt8?
    public var maxVolumePercent: Int?
    public var eq: [Int]?            // 7バンド dB
    public var dspOn: Bool?
    public var dspProgram: Int?
    public var liveness: [Int: Int] = [:]
    public var modelName: String?
    public var firmware: String?

    public init() {}

    /// 音量の上限（表示値）。最大音量% の割合。不明なときは最小の 50% 相当で安全側。
    public func volumeCap(uiLimit: Int) -> Int {
        let mv = maxVolumePercent ?? 50
        return min(uiLimit, 80 * mv / 100)
    }

    @discardableResult
    public mutating func apply(_ f: Frame) -> Bool {
        guard [Frame.Kind.getResponse, Frame.Kind.setResponse, Frame.Kind.notify].contains(f.type), f.function != 0 else {
            return false
        }
        let d = f.data
        switch f.function {
        case FuncID.power where !d.isEmpty:
            power = (d[0] == 0x10)
            powerTransition = (d[0] == 0x0F)
        case FuncID.volume where d.count >= 4:
            volume = 80 + Int(Int8(bitPattern: d[1]))
        case FuncID.mute where !d.isEmpty:
            mute = d[0] != 0
        case FuncID.balance where !d.isEmpty:
            balance = Int(Int8(bitPattern: d[0]))   // 負=左寄り、正=右寄り
        case FuncID.input where !d.isEmpty:
            input = d[0]
        case FuncID.maxVolume where !d.isEmpty:
            maxVolumePercent = Int(d[0])
        case FuncID.eq where d.count >= 8:
            eq = d[1...7].map { Int(Int8(bitPattern: $0)) }
        case FuncID.dspMode where d.count >= 2:
            dspOn = d[0] != 0
            // VDD を選ぶと番号が 0x16 で返る。上位4ビットの意味は不明なので、下位4ビットを番号として読む
            dspProgram = d[1] & 0x0F < 7 ? Int(d[1] & 0x0F) : nil
        case FuncID.liveness where d.count >= 2 && f.type != Frame.Kind.notify:
            liveness[Int(d[0])] = Int(d[1])
        case 0x04 where f.type == Frame.Kind.getResponse && d.count > 2:
            modelName = String(bytes: d[2...].prefix { $0 != 0 }, encoding: .ascii)
        case 0xF0 where f.type == Frame.Kind.getResponse:
            firmware = String(bytes: d.prefix { $0 != 0 }, encoding: .ascii)
        default:
            return false
        }
        return true
    }
}
