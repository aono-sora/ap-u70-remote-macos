import Foundation

/// AP-U70 の16バイトフレーム。仕様は docs/PROTOCOL.md。
/// [0]=種別 [1]=0 [2]=機能ID [3]=データ長 [4..]=データ [15]=チェックサム(~sum(0..14))
public struct Frame: Equatable {
    public enum Kind {
        public static let set: UInt8 = 0x02
        public static let get: UInt8 = 0x22
        public static let setResponse: UInt8 = 0xC0
        public static let getResponse: UInt8 = 0xE0
        public static let notify: UInt8 = 0x80
    }

    public var type: UInt8
    public var function: UInt8
    public var data: [UInt8]

    public init(type: UInt8, function: UInt8, data: [UInt8] = []) {
        self.type = type
        self.function = function
        self.data = data
    }

    public static func checksum(_ bytes: [UInt8]) -> UInt8 {
        ~bytes[0..<15].reduce(UInt8(0)) { $0 &+ $1 }
    }

    public func encode() -> [UInt8] {
        precondition(data.count <= 11, "データは最大11バイト")
        var b = [UInt8](repeating: 0, count: 16)
        b[0] = type
        b[2] = function
        b[3] = UInt8(data.count)
        for (i, d) in data.enumerated() { b[4 + i] = d }
        b[15] = Frame.checksum(b)
        return b
    }

    /// チェックサムが合わない/長さ不正のフレームは nil
    public static func decode(_ b: [UInt8]) -> Frame? {
        guard b.count >= 16, checksum(b) == b[15], b[3] <= 11 else { return nil }
        return Frame(type: b[0], function: b[2], data: Array(b[4..<(4 + Int(b[3]))]))
    }

    /// 本体からのエラー応答 (機能ID=0, data=[失敗した機能ID, コード])
    public var errorInfo: (function: UInt8, code: UInt8)? {
        guard function == 0, data.count >= 2,
              type == Kind.getResponse || type == Kind.setResponse else { return nil }
        return (data[0], data[1])
    }
}
