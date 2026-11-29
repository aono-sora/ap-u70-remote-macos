import SwiftUI

@main
struct APU70RemoteApp: App {
    @StateObject private var amp = AmpController()

    /// メニューバー用の「U70」アイコン(角丸の地から文字を抜いたテンプレート画像。明暗はOSが合わせる)
    private static let menuIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 28, height: 16), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
            let text = NSAttributedString(string: "U70", attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .heavy), .foregroundColor: NSColor.black])
            let s = text.size()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            text.draw(at: NSPoint(x: (rect.width - s.width) / 2, y: (rect.height - s.height) / 2))
            return true
        }
        image.isTemplate = true
        return image
    }()

    var body: some Scene {
        // メニューバー常駐（Dockには出さない。Info.plist の LSUIElement）
        MenuBarExtra {
            ContentView(amp: amp)
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: Self.menuIcon)
                    .opacity(amp.connected ? 1 : 0.45)
                if amp.connected, let v = amp.state.volume { Text("\(v)").monospacedDigit() }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
