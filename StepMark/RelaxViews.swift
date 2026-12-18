import SwiftUI
import UIKit

// MARK: - 跟练会话模型（纯计时，无视频）

final class RelaxSessionModel: ObservableObject {
    let course: RelaxCourse

    @Published private(set) var elapsed: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isFinished = false

    private var timer: Timer?

    init(course: RelaxCourse) {
        self.course = course
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: 计算属性

    var totalSeconds: Double { Double(course.totalSeconds) }

    var progress: Double {
        totalSeconds > 0 ? min(1, max(0, elapsed / totalSeconds)) : 0
    }

    var remaining: Double { max(0, totalSeconds - elapsed) }

    var currentStepIndex: Int {
        var acc = 0.0
        for (i, step) in course.steps.enumerated() {
            acc += Double(step.seconds)
            if elapsed < acc { return i }
        }
        return max(0, course.steps.count - 1)
    }

    var currentStep: RelaxStep? {
        guard !course.steps.isEmpty else { return nil }
        return course.steps[min(currentStepIndex, course.steps.count - 1)]
    }

    var stepRemaining: Double {
        guard !course.steps.isEmpty else { return 0 }
        let idx = currentStepIndex
        let end = startTime(of: idx + 1)
        return max(0, end - elapsed)
    }

    var stepProgress: Double {
        guard let step = currentStep, step.seconds > 0 else { return 0 }
        return max(0, min(1, 1 - stepRemaining / Double(step.seconds)))
    }

    func startTime(of index: Int) -> Double {
        course.steps.prefix(max(0, index)).reduce(0) { $0 + Double($1.seconds) }
    }

    // MARK: 控制

    func play() {
        guard !isFinished else { return }
        isPlaying = true
        startTimer()
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func pause() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func stop() {
        pause()
    }

    func restart() {
        elapsed = 0
        isFinished = false
        play()
    }

    func finish() {
        timer?.invalidate()
        timer = nil
        isPlaying = false
        isFinished = true
        UIApplication.shared.isIdleTimerDisabled = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func jump(to index: Int) {
        guard !course.steps.isEmpty else { return }
        let clamped = max(0, min(course.steps.count - 1, index))
        elapsed = startTime(of: clamped)
        isFinished = false
        if !isPlaying { play() }
    }

    func nextStep() {
        let idx = currentStepIndex
        if idx + 1 >= course.steps.count {
            finish()
            return
        }
        elapsed = startTime(of: idx + 1)
        isFinished = false
    }

    func previousStep() {
        let idx = currentStepIndex
        let start = startTime(of: idx)
        if elapsed - start > 3 {
            elapsed = start
            return
        }
        elapsed = startTime(of: max(0, idx - 1))
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard isPlaying, !isFinished else { return }
        elapsed = min(totalSeconds, elapsed + 0.2)
        if elapsed >= totalSeconds {
            finish()
        }
    }
}

// MARK: - 入口卡片

struct RelaxEntryCard: View {
    var subtitle: String = "图文讲解 · 跟练计时"
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Card(padding: 14) {
                HStack(spacing: 10) {
                    Text("🧘")
                        .font(.system(size: 18))
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.brand.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("放松拉伸")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.textMuted)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 课程列表

struct RelaxHomeView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.appBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        header
                        ForEach(RelaxLibrary.courses) { course in
                            NavigationLink {
                                RelaxPlayerView(course: course)
                            } label: {
                                courseCard(course)
                            }
                            .buttonStyle(.plain)
                        }
                        Text("动作放慢、保持呼吸；出现疼痛请立即停止。")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("放松拉伸")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                Text("图文讲解 · 选一个开始，照着做就行")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMuted)
            }
            Spacer()
            IconButton(systemName: "xmark") { dismiss() }
        }
    }

    private func courseCard(_ course: RelaxCourse) -> some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.brand.opacity(0.24), Color.brand2.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text(course.emoji)
                        .font(.system(size: 26))
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    Text(course.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Text(course.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Pill(text: course.area)
                        Text("\(course.steps.count) 个动作 · \(course.totalSeconds) 秒")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textMuted)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.textMuted)
            }
        }
    }
}

// MARK: - 图文讲解跟练页

struct RelaxPlayerView: View {
    @StateObject private var model: RelaxSessionModel
    @Environment(\.dismiss) private var dismiss

    init(course: RelaxCourse) {
        _model = StateObject(wrappedValue: RelaxSessionModel(course: course))
    }

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            VStack(spacing: 10) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        stepCard
                        tipsCard
                        progressArea
                        stepsList
                        Text("动作放慢、保持呼吸；出现疼痛请立即停止。")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.bottom, 4)
                }
                controls
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 12)

            if model.isFinished {
                Color.black.opacity(0.55).ignoresSafeArea()
                finishCard
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onAppear { model.play() }
        .onDisappear { model.stop() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                model.stop()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surface))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.hairline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(model.course.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Text(model.course.subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Pill(text: model.course.area)
        }
    }

    private var stepCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("第 \(model.currentStepIndex + 1) / \(model.course.steps.count) 个动作")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.textMuted)
                    Spacer()
                    Text("剩 \(Int(ceil(model.stepRemaining))) 秒")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.brand)
                        .monospacedDigit()
                }

                if let step = model.currentStep {
                    Text(step.title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                    Text(step.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textPrimary.opacity(0.86))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.10))
                        Capsule()
                            .fill(Color.brand)
                            .frame(width: max(4, geo.size.width * CGFloat(model.stepProgress)))
                    }
                }
                .frame(height: 5)

                Text(model.isPlaying ? "照着讲解做，计时结束自动进入下一个动作" : "已暂停 · 点下方继续")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.textMuted)
            }
        }
    }

    private var tipsCard: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("放松小贴士")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.textMuted)
                ForEach(model.course.tips, id: \.self) { tip in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(Color.brand)
                            .frame(width: 5, height: 5)
                            .padding(.top, 5)
                        Text(tip)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textPrimary.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var progressArea: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule()
                        .fill(Color.brandGradient)
                        .frame(width: max(6, geo.size.width * CGFloat(model.progress)))
                }
            }
            .frame(height: 6)
            HStack {
                Text("总进度")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.textMuted)
                Spacer()
                Text("还剩 " + Fmt.elapsed(model.remaining))
                    .font(.system(size: 10))
                    .foregroundStyle(Color.textMuted)
                    .monospacedDigit()
            }
        }
    }

    private var stepsList: some View {
        VStack(spacing: 6) {
            ForEach(model.course.steps.indices, id: \.self) { index in
                let step = model.course.steps[index]
                Button {
                    model.jump(to: index)
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(
                                    index == model.currentStepIndex && !model.isFinished
                                        ? Color.brand
                                        : Color.surface2
                                )
                                .frame(width: 22, height: 22)
                            if index < model.currentStepIndex || model.isFinished {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.brand)
                            } else {
                                Text("\(index + 1)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(index == model.currentStepIndex ? Color.ink : Color.textMuted)
                            }
                        }
                        Text(step.title)
                            .font(.system(size: 12, weight: index == model.currentStepIndex ? .semibold : .regular))
                            .foregroundStyle(index == model.currentStepIndex ? Color.textPrimary : Color.textMuted)
                        Spacer(minLength: 0)
                        Text("\(step.seconds)s")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textMuted)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                index == model.currentStepIndex && !model.isFinished
                                    ? Color.brand.opacity(0.10)
                                    : Color.surface
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 28) {
            Button {
                model.previousStep()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Color.surface))
                    .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                model.toggle()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.brandGradient)
                        .frame(width: 64, height: 64)
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.ink)
                }
            }
            .buttonStyle(.plain)
            .disabled(model.isFinished)
            .opacity(model.isFinished ? 0.5 : 1)

            Button {
                model.nextStep()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Color.surface))
                    .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var finishCard: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.brand)
                    .frame(width: 52, height: 52)
                Image(systemName: "checkmark")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.ink)
            }
            Text("放松完成")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.textPrimary)
            Text("照着讲解做完了，辛苦啦")
                .font(.system(size: 12))
                .foregroundStyle(Color.textMuted)
            HStack(spacing: 10) {
                Button {
                    model.restart()
                } label: {
                    Text("再来一遍")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.brand)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Capsule().fill(Color.brand.opacity(0.16)))
                }
                .buttonStyle(.plain)

                Button {
                    model.pause()
                    dismiss()
                } label: {
                    Text("返回")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Capsule().fill(Color.surface2))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 30)
    }
}
