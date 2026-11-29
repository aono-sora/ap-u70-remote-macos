import Foundation

/// 音量スライダーの追従ロジック。ドラッグ中の目標値へ、一定間隔で1歩ずつ近づける。
/// 上げ方向は1歩を `raiseStep` 目盛りまでに制限し、急な跳ね上がりを防ぐ。下げは目標へ直接動く。
/// 目標は常に 0...cap に収める。
public struct VolumeFollower {
    public let raiseStep: Int
    public private(set) var target: Int?
    public private(set) var sent: Int?
    public private(set) var start: Int?

    public init(raiseStep: Int = 3) { self.raiseStep = max(1, raiseStep) }

    /// スライダーが動いた。current は本体の現在値（最初の1回だけ使う）。
    public mutating func setTarget(_ n: Int, cap: Int, current: Int?) {
        target = min(max(n, 0), max(cap, 0))
        if start == nil { start = current }
        if sent == nil { sent = current }
    }

    /// 次に送る値。もう目標に着いていれば nil。
    public mutating func next(cap: Int) -> Int? {
        guard let t = target else { return nil }
        let t2 = min(t, max(cap, 0))
        let cur = sent ?? t2
        if cur == t2 { return nil }
        let n = t2 > cur ? min(t2, cur + raiseStep) : t2
        sent = n
        return n
    }

    public var isIdle: Bool { target == nil || target == sent }

    public mutating func reset() { target = nil; sent = nil; start = nil }
}
