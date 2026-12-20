import SwiftUI
import APU70Core

struct ContentView: View {
    @ObservedObject var amp: AmpController
    @State private var volumeDraft: Double = 0
    @State private var editingVolume = false
    @State private var balanceDraft: Double = 0
    @State private var editingBalance = false
    @State private var maxVolDraft: Double = 50
    @State private var confirmMaxVol = false
    @State private var livenessDraft: Double = 0
    @State private var eqDraft: [Double] = Array(repeating: 0, count: 7)
    @State private var editingEQ: Int? = nil
    @State private var registeringEQ = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                GroupBox("音量") { volumeSection }
                GroupBox("左右バランス") { balanceSection }
                GroupBox("入力") { inputSection }
                GroupBox("最大音量") { maxVolumeSection }
                GroupBox("イコライザー（7バンド ±6dB）") { eqSection }
                GroupBox("DSP") { dspSection }
                GroupBox("ログ") { logSection }
            }
            .padding(16)
        }
        .frame(width: 540, height: 700)
        .onAppear(perform: syncDrafts)
        .onChange(of: amp.state.volume) { v in if !editingVolume, let v { volumeDraft = Double(v) } }
        .onChange(of: volumeDraft) { v in
            // ドラッグ中・キーボード操作中の値を、そのつど追従して送る（本体の値と同じなら何もしない）
            if Int(v) != amp.state.volume || editingVolume { amp.volumeDragged(Int(v)) }
        }
        .onChange(of: amp.state.balance) { v in if !editingBalance, let v { balanceDraft = Double(v) } }
        .onChange(of: balanceDraft) { v in
            // ドラッグ中は1目盛りごとに送る（本体の値と同じなら何もしない）
            if editingBalance && Int(v) != amp.state.balance { amp.setBalance(Int(v)) }
        }
        .onChange(of: amp.state.maxVolumePercent) { v in if let v { maxVolDraft = Double(v) } }
        .onChange(of: amp.state.eq) { v in if editingEQ == nil, let v { eqDraft = v.map(Double.init) } }
        .onChange(of: amp.state.dspProgram) { _ in syncLiveness() }
        .onChange(of: amp.state.liveness) { _ in syncLiveness() }
    }

    /// 画面が作られた時点の本体の値を、つまみの位置に反映する。
    /// メニューバー版では画面が初めて開かれる前に取得が終わっているため、onChange だけでは追従できない。
    private func syncDrafts() {
        if let v = amp.state.volume { volumeDraft = Double(v) }
        if let v = amp.state.balance { balanceDraft = Double(v) }
        if let v = amp.state.maxVolumePercent { maxVolDraft = Double(v) }
        if let v = amp.state.eq { eqDraft = v.map(Double.init) }
        syncLiveness()
    }

    private func syncLiveness() {
        if let p = amp.state.dspProgram, let v = amp.state.liveness[p] { livenessDraft = Double(v) }
    }

    // MARK: ヘッダ
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(amp.connected ? .green : .red).frame(width: 10, height: 10)
                Text(amp.status).font(.headline)
                Spacer()
                powerButton
                Button("再取得") { amp.refreshAll() }.disabled(!amp.connected)
                Button("終了") { NSApplication.shared.terminate(nil) }
            }
            HStack(spacing: 12) {
                if let m = amp.state.modelName { Text(m) }
                if let f = amp.state.firmware { Text("FW \(f)") }
                if let p = amp.state.power { Text("電源 \(p ? "ON" : "OFF")") }
            }.font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: 電源
    @ViewBuilder private var powerButton: some View {
        if amp.state.powerTransition {
            ProgressView().controlSize(.small)
            Text("起動中…").font(.caption)
        } else if let on = amp.state.power {
            // 文字と色は「現在の状態」を表す。押すと反対の状態に切り替える。
            Button { amp.setPower(!on) } label: { Label(on ? "電源 ON" : "電源 OFF", systemImage: "power") }
                .buttonStyle(PowerButtonStyle(isOn: on))
                .disabled(!amp.connected)
                .help(on ? "押すと電源を切ります" : "押すと電源を入れます")
        }
    }

    // MARK: 音量
    private var volumeSection: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(amp.state.volume == nil ? "-" : String(Int(volumeDraft))).font(.system(size: 34, weight: .semibold).monospacedDigit())
                Text("（上限 \(amp.volumeCap)）").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle(isOn: Binding(get: { amp.state.mute ?? false }, set: { amp.setMute($0) })) {
                    Label("ミュート", systemImage: (amp.state.mute ?? false) ? "speaker.slash.fill" : "speaker.wave.2")
                }.toggleStyle(.button)
            }
            Slider(value: $volumeDraft, in: 0...Double(max(amp.volumeCap, 1)), step: 1) { editing in
                editingVolume = editing
                if !editing {
                    amp.volumeDragEnded()
                }
            }
            .disabled(!amp.controlsEnabled || amp.state.volume == nil)
        }.padding(6)
    }

    // MARK: 左右バランス
    private var balanceSection: some View {
        HStack {
            Text("L")
            Slider(value: $balanceDraft, in: -12...12, step: 1) { editing in
                editingBalance = editing
                if !editing && Int(balanceDraft) != amp.state.balance { amp.setBalance(Int(balanceDraft)) }
            }
            Text("R")
            Text(amp.state.balance == nil ? "-" : balanceText(Int(balanceDraft))).monospacedDigit().frame(width: 44)
            Button("中央") { balanceDraft = 0; amp.setBalance(0) }
        }
        .disabled(!amp.controlsEnabled || amp.state.balance == nil)
        .padding(6)
    }
    private func balanceText(_ v: Int) -> String { v == 0 ? "中央" : (v < 0 ? "L \(-v)" : "R \(v)") }

    // MARK: 入力
    private var inputSection: some View {
        HStack {
            ForEach(AmpInput.allCases) { i in
                Button(i.rawValue) { amp.setInput(i) }
                    .buttonStyle(.bordered)
                    .tint(amp.state.input == i.code ? .accentColor : nil)
                    .disabled(!amp.controlsEnabled)
            }
        }.padding(6)
    }

    // MARK: 最大音量
    private var maxVolumeSection: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("現在 \(amp.state.maxVolumePercent.map(String.init) ?? "-")%").font(.headline)
                Text("アプリから送れる音量の上限。本体のダイヤルには影響しません（AP-U70 は90%まで）").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Slider(value: $maxVolDraft, in: 50...90, step: 1)
                Text("\(Int(maxVolDraft))%").monospacedDigit().frame(width: 48)
                Button("適用") {
                    if Int(maxVolDraft) > (amp.state.maxVolumePercent ?? 50) { confirmMaxVol = true }
                    else { amp.setMaxVolume(Int(maxVolDraft)) }
                }.disabled(!amp.controlsEnabled)
            }
            HStack {
                Text("画面の安全上限").font(.caption)
                Slider(value: Binding(get: { Double(amp.uiVolumeLimit) }, set: { amp.uiVolumeLimit = Int($0) }), in: 20...79, step: 1)
                Text("\(amp.uiVolumeLimit)").monospacedDigit().frame(width: 32)
                    .foregroundStyle(amp.uiVolumeLimit > AmpController.defaultUIVolumeLimit ? .orange : .primary)
            }
            Text("画面から送る音量の上限（実際の上限は、この値と最大音量から決まる小さい方）。既定は\(AmpController.defaultUIVolumeLimit)").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(6)
        .confirmationDialog("最大音量を \(Int(maxVolDraft))% に上げますか？", isPresented: $confirmMaxVol, titleVisibility: .visible) {
            Button("上げる", role: .destructive) { amp.setMaxVolume(Int(maxVolDraft)) }
            Button("キャンセル", role: .cancel) { maxVolDraft = Double(amp.state.maxVolumePercent ?? 50) }
        } message: {
            Text("音量の上限が上がります。スピーカーとアンプの接続・再生中の音量を確認してください。")
        }
    }

    // MARK: EQ
    private var eqSection: some View {
        VStack {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(0..<7, id: \.self) { i in
                    VStack {
                        Text(String(format: "%+d", Int(eqDraft[i]))).font(.caption.monospacedDigit())
                        VerticalSlider(value: $eqDraft[i], range: -6...6) { editing in
                            editingEQ = editing ? i : nil
                            if !editing { amp.setEQ(band: i, db: Int(eqDraft[i])) }
                        }
                        .frame(width: 30, height: 120)
                        .disabled(!amp.controlsEnabled)
                        Text(eqBandLabels[i]).font(.caption)
                    }
                }
                Spacer()
                Button("FLAT") { amp.eqFlat() }.disabled(!amp.controlsEnabled)
            }
            eqPresetRow
        }.padding(6)
    }

    // MARK: EQ ユーザープリセット
    /// 「登録」を押してからプリセットを押すと、いま画面に出ているEQを記録する。押さないときは、記録した設定を呼び出して本体へ設定する。
    private var eqPresetRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(registeringEQ ? "登録中…" : "登録") { registeringEQ.toggle() }
                    .buttonStyle(.bordered)
                    .tint(registeringEQ ? .orange : nil)
                ForEach(0..<AmpController.eqPresetCount, id: \.self) { i in
                    let preset = amp.eqPresets[i]
                    let isCurrent = preset != nil && preset == amp.state.eq
                    Button(preset == nil ? "プリセット\(i + 1)（空）" : "プリセット\(i + 1)") {
                        if registeringEQ {
                            amp.saveEQPreset(i, values: eqDraft.map { Int($0.rounded()) })
                            registeringEQ = false
                        } else if let v = amp.applyEQPreset(i) {
                            eqDraft = v.map(Double.init)
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(registeringEQ ? .orange : (isCurrent ? .accentColor : nil))
                    .disabled(registeringEQ ? false : (preset == nil || !amp.controlsEnabled))
                }
                Spacer()
            }
            if registeringEQ {
                Text("記録先のプリセットを押してください（いまのスライダーの値を保存します）。もう一度「登録中…」を押すと取り消します。")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    // MARK: DSP
    private var dspSection: some View {
        VStack(alignment: .leading) {
            HStack {
                Button("OFF") { amp.setDSP(nil) }
                    .buttonStyle(.bordered).tint(amp.state.dspOn == false ? .accentColor : nil)
                ForEach(0..<7, id: \.self) { i in
                    Button(dspProgramNames[i]) { amp.setDSP(i) }
                        .buttonStyle(.bordered)
                        .tint(amp.state.dspOn == true && amp.state.dspProgram == i ? .accentColor : nil)
                }
            }.disabled(!amp.controlsEnabled)
            if let p = amp.state.dspProgram {
                HStack {
                    Text("Liveness（\(dspProgramNames[p])）").font(.caption)
                    Slider(value: $livenessDraft, in: 0...10, step: 1) { editing in
                        if !editing { amp.setLiveness(program: p, value: Int(livenessDraft)) }
                    }
                    Text("\(Int(livenessDraft))").monospacedDigit().frame(width: 24)
                }
                Text("Liveness は HALL と JAZZ でのみ有効です。").font(.caption2).foregroundStyle(.secondary)
            }
        }.padding(6)
    }

    // MARK: ログ
    private var logSection: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Text(amp.logLines.joined(separator: "\n"))
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                Color.clear.frame(height: 1).id("end")
            }
            .frame(height: 140)
            .onChange(of: amp.logLines.count) { _ in proxy.scrollTo("end") }
        }
    }
}


/// 電源ボタン。ONは青く押し込まれた見た目、OFFは灰色で浮いた見た目。
struct PowerButtonStyle: ButtonStyle {
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let sunken = isOn || configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 6)
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .offset(y: sunken ? 1 : 0)
            .background(shape.fill(isOn ? Color(red: 0.0, green: 0.45, blue: 0.95) : Color(white: 0.55))
                .shadow(color: .black.opacity(sunken ? 0 : 0.35), radius: 1, y: 1.5))
            // 凹み: 上の縁に影。浮き: 下に影。
            .overlay(shape.stroke(Color.black.opacity(0.45), lineWidth: 3)
                .blur(radius: 1.5).offset(y: 1.5).mask(shape).opacity(sunken ? 1 : 0))
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// 縦型スライダー（整数刻み）。ドラッグ中は onEditing(true)、離したら onEditing(false)。
struct VerticalSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var onEditing: (Bool) -> Void = { _ in }
    @State private var dragging = false

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            let ratio = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.secondary.opacity(0.25)).frame(width: 4)
                Capsule().fill(Color.accentColor.opacity(0.6)).frame(width: 4, height: max(0, h * ratio))
                Circle().fill(Color.white).overlay(Circle().stroke(Color.gray.opacity(0.5)))
                    .frame(width: 18, height: 18)
                    .offset(y: -(h - 18) * ratio)
            }
            .frame(width: g.size.width, height: h, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !dragging { dragging = true; onEditing(true) }
                    let r = min(max(1 - (v.location.y - 9) / max(h - 18, 1), 0), 1)
                    value = (range.lowerBound + r * (range.upperBound - range.lowerBound)).rounded()
                }
                .onEnded { _ in dragging = false; onEditing(false) })
        }
    }
}
