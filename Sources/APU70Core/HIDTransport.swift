import Foundation
import IOKit.hid

/// AP-U70 (VID 0x0499 / PID 0x3103) との HID 通信。
/// 入出力とも16バイト・Report ID なし（docs/PROTOCOL.md §2）。コールバックはメインの RunLoop で呼ばれる。
public final class HIDTransport {
    public static let vendorID = 0x0499
    public static let productID = 0x3103
    public static let reportSize = 16

    public var onFrame: (([UInt8]) -> Void)?
    public var onConnection: ((Bool, String) -> Void)?

    private var manager: IOHIDManager
    private var device: IOHIDDevice?
    private let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [kIOHIDVendorIDKey: HIDTransport.vendorID,
                                    kIOHIDProductIDKey: HIDTransport.productID]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<HIDTransport>.fromOpaque(ctx).takeUnretainedValue().attach(dev)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<HIDTransport>.fromOpaque(ctx).takeUnretainedValue().detach(dev)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    /// 接続の監視を開始。デバイスが既にあれば onConnection(true) が呼ばれる。
    public func start() {
        // 入力監視の許可が無いと、HIDデバイスが黙って見えなくなる。要求ダイアログを出し、状態を知らせる。
        let acc = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        onConnection?(false, "入力監視の状態: \(acc.rawValue)（0=許可,1=拒否,2=未決定）")
        if acc != kIOHIDAccessTypeGranted {
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            onConnection?(false, "入力監視の許可が必要です。システム設定→プライバシーとセキュリティ→入力監視で「AP-U70 Remote」をオンにし、アプリを再起動してください")
        }
        let r = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if r != kIOReturnSuccess {
            onConnection?(false, String(format: "HIDを開けません (0x%08x)。システム設定の「プライバシーとセキュリティ」→「入力監視」を確認してください", r))
        }
    }

    private func attach(_ dev: IOHIDDevice) {
        guard device == nil else { return }
        let r = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else {
            onConnection?(false, String(format: "デバイスを開けません (0x%08x)", r))
            return
        }
        device = dev
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(dev, inputBuffer, 64, { ctx, _, _, _, _, report, length in
            guard let ctx else { return }
            let me = Unmanaged<HIDTransport>.fromOpaque(ctx).takeUnretainedValue()
            me.onFrame?(Array(UnsafeBufferPointer(start: report, count: length)))
        }, ctx)
        let name = IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String ?? "AP-U70"
        onConnection?(true, name)
    }

    private func detach(_ dev: IOHIDDevice) {
        guard let d = device, d == dev else { return }
        device = nil
        onConnection?(false, "未接続（取り外されました）")
    }

    /// 16バイトの Output レポートを送る。成功なら true。
    @discardableResult
    public func send(_ bytes: [UInt8]) -> Bool {
        guard let dev = device, bytes.count == HIDTransport.reportSize else { return false }
        let r = bytes.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 0, $0.baseAddress!, bytes.count)
        }
        return r == kIOReturnSuccess
    }
}
