import SwiftUI

/// The stretch of concentrated work on the main screen: what for, how long still, and large buttons for somebody who looks up only for a moment
struct FocusCard: View {
    @ObservedObject var viewModel: SessionViewModel
    let focus: FocusSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { time in
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "timer").foregroundStyle(Color.hudOK)
                    Text(focus.goal.isEmpty ? tr("Concentrating", "집중 시간") : focus.goal)
                        .font(.body.weight(.medium)).foregroundStyle(Color.hudInk).lineLimit(2)
                    Spacer(minLength: 8)
                    Text(clock(time.date)).font(.system(size: 22, weight: .semibold).monospacedDigit()).foregroundStyle(Color.hudInk)
                }
                if focus.phase(at: time.date) == .ended {
                    Text(tr("How often did your mind wander?", "딴생각은 얼마나 났어요?")).font(.subheadline).foregroundStyle(Color.hudMuted)
                    HStack(spacing: 8) {
                        ForEach(FocusDrift.allCases, id: \.self) { drift in
                            button(tr(drift.english, drift.korean)) { viewModel.closeFocus(drift) }
                        }
                    }
                } else {
                    if let note = focus.resumeNote, focus.pausedAt != nil {
                        Text(tr("Next: \(note)", "돌아와서 먼저: \(note)")).font(.subheadline).foregroundStyle(Color.hudMuted).lineLimit(2)
                    }
                    HStack(spacing: 8) {
                        if viewModel.canPark, focus.pausedAt == nil {
                            button(focus.parked.isEmpty ? tr("Put a thought down", "맡기기") : tr("Put down (\(focus.parked.count))", "맡기기 (\(focus.parked.count))")) { viewModel.parkThought() }
                        }
                        if focus.phase(at: time.date) != .over {
                            button(focus.pausedAt == nil ? tr("Pause", "멈춤") : tr("Go on", "이어 하기")) { viewModel.toggleFocus(pauses: focus.pausedAt == nil) }
                        }
                        button(tr("End", "끝내기")) { viewModel.endFocus() }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .hudPanel(border: Color.hudOK.opacity(0.5), glow: .clear, tint: .hudOK)
    }

    private func clock(_ now: Date) -> String {
        switch focus.phase(at: now) {
        case .running(let left): return Self.minutes(left.rounded(.up))
        case .over: return "+" + Self.minutes(focus.worked(at: now) - Double(focus.minutes) * 60)
        case .paused: return Self.minutes(max(0, Double(focus.minutes) * 60 - focus.worked(at: now)))
        case .ended: return tr("\(focus.minutesWorked) min", "\(focus.minutesWorked)분")
        }
    }

    private static func minutes(_ seconds: TimeInterval) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 15, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(Color.hudInk)
                .frame(maxWidth: .infinity, minHeight: 44)
                .hudPanel(border: .hudLineStrong, glow: .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}
