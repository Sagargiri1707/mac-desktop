import SwiftUI
import TideCore

func temperature(_ celsius: Double) -> String {
    Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(
        .measurement(
            width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
}

extension Lettering {
    var design: Font.Design {
        switch self {
        case .rounded: .rounded
        case .serif: .serif
        case .typewriter: .monospaced
        }
    }

    func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let design: NSFontDescriptor.SystemDesign =
            switch self {
            case .rounded: .rounded
            case .serif: .serif
            case .typewriter: .monospaced
            }
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }
}

/// What a widget looks like. The Dock draws this to a picture whenever its facts change.
struct WidgetFace: View {
    let kind: WidgetKind
    let center: WidgetCenter
    let settings: WidgetSettings
    /// Whole-Mac CPU use, from 0 to 1.
    let cpu: Double?
    let theme: Theme
    let size: CGSize
    /// For a picture other people will see: no meeting title and no city.
    var isPublic = false

    private var unit: CGFloat { size.height }
    private var design: Font.Design { theme.lettering.design }
    private var corner: CGFloat { min(theme.corner * 0.67, 0.5) }
    private var strong: Font { .system(size: unit * 0.24, weight: .semibold, design: design) }
    private var small: Font { .system(size: unit * 0.19, weight: .medium, design: design) }

    var body: some View {
        content
            .foregroundStyle(theme.labelText.color)
            .lineLimit(1)
            .padding(.horizontal, unit * 0.14)
            .frame(width: size.width, height: size.height)
            .background(
                theme.labelBackground.color, in: .rect(cornerRadius: unit * corner, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: unit * corner, style: .continuous)
                    .strokeBorder(theme.edge.color, lineWidth: 0.5)
            }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .music: music
        case .meeting: meeting
        case .reminders: reminders
        case .weather: weather
        case .stats: stats
        case .timer: timer
        }
    }

    private func lines(_ first: String, _ second: String) -> some View {
        VStack(alignment: .leading, spacing: unit * 0.02) {
            Text(first).font(strong)
            Text(second).font(small).opacity(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var music: some View {
        HStack(spacing: unit * 0.12) {
            ZStack {
                RoundedRectangle(cornerRadius: unit * 0.13).fill(theme.fill.color.gradient)
                if let art = center.artwork {
                    Image(nsImage: art).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").font(strong).foregroundStyle(.white)
                }
            }
            .frame(width: unit * 0.7, height: unit * 0.7)
            .clipShape(.rect(cornerRadius: unit * 0.13))
            lines(center.track?.title ?? "Music", center.track?.artist ?? "Nothing playing")
            Image(systemName: center.track?.isPlaying == true ? "pause.fill" : "play.fill")
                .font(.system(size: unit * 0.28)).frame(width: unit * 0.36)
            Image(systemName: "forward.fill").font(.system(size: unit * 0.22)).frame(width: unit * 0.34)
        }
    }

    @ViewBuilder private var meeting: some View {
        HStack(spacing: unit * 0.12) {
            Image(systemName: "calendar").font(.system(size: unit * 0.34)).foregroundStyle(theme.fill.color)
                .overlay(alignment: .topTrailing) {
                    if !isPublic && !center.invites.isEmpty {
                        Text("\(center.invites.count)")
                            .font(.system(size: unit * 0.17, weight: .bold, design: design))
                            .foregroundStyle(.white).fixedSize()
                            .padding(.horizontal, unit * 0.055)
                            .frame(minWidth: unit * 0.24, minHeight: unit * 0.24)
                            .background(Theme.warning.color, in: .capsule)
                            .offset(x: unit * 0.1, y: -unit * 0.12)
                    }
                }
                .padding(.trailing, isPublic || center.invites.isEmpty ? 0 : unit * 0.07)
            if isPublic {
                lines("Next meeting", "On my calendar")
            } else if center.calendarPermission != .allowed {
                lines("Next meeting", "Click to allow Calendar")
            } else if let next = center.meeting {
                lines(next.title, next.countdown(at: Date()))
                if next.link != nil {
                    Text("Join").font(small.bold()).foregroundStyle(theme.labelBackground.color)
                        .padding(.horizontal, unit * 0.14).padding(.vertical, unit * 0.07)
                        .background(theme.labelText.color, in: .capsule)
                }
            } else if let invite = center.invites.first {
                lines(invite.title, "Invite · " + friendlyDate(invite.start, hasTime: true, at: Date()))
            } else {
                lines("No meetings", "Next 24 hours")
            }
        }
    }

    @ViewBuilder private var reminders: some View {
        let shown = center.ticked ?? center.reminders.first
        let isTicked = center.ticked != nil
        HStack(spacing: unit * 0.12) {
            Image(
                systemName: isPublic || shown == nil
                    ? "checklist" : isTicked ? "checkmark.circle.fill" : "circle"
            )
            .font(.system(size: unit * 0.34)).foregroundStyle(theme.fill.color).frame(width: unit * 0.42)
            if isPublic {
                lines("Reminders", "On my list")
            } else if center.remindersPermission != .allowed {
                lines("Reminders", "Click to allow")
            } else if let shown {
                VStack(alignment: .leading, spacing: unit * 0.02) {
                    Text(shown.title).font(strong).strikethrough(isTicked)
                    Text(isTicked ? "Done · click to undo" : Self.due(shown)).font(small)
                        .foregroundStyle(
                            !isTicked && shown.isOverdue(at: Date())
                                ? Theme.warning.color : theme.labelText.color.opacity(0.72))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isTicked && center.reminders.count > 1 {
                    Text("+\(center.reminders.count - 1)").font(small).opacity(0.72)
                }
            } else {
                lines("All done", "No reminders")
            }
        }
    }

    static func due(_ reminder: Reminder) -> String {
        guard let due = reminder.due else { return "No date" }
        let date = friendlyDate(due, hasTime: reminder.hasTime, at: Date())
        guard reminder.isOverdue(at: Date()) else { return date }
        // Only the time fits when it was due earlier today.
        if reminder.hasTime, let due = reminder.due, Calendar.current.isDateInToday(due) {
            return "Overdue · " + due.formatted(date: .omitted, time: .shortened)
        }
        return "Overdue · " + date
    }

    @ViewBuilder private var weather: some View {
        if let now = center.weather {
            HStack(spacing: unit * 0.1) {
                // Multicolour clouds are white, which vanishes on a light background.
                Image(systemName: now.symbol)
                    .symbolRenderingMode(
                        theme.labelText.red > 0.5 || theme.labelText.green > 0.5 ? .multicolor : .hierarchical
                    )
                    .foregroundStyle(theme.fill.color)
                    .font(.system(size: unit * 0.36)).frame(width: unit * 0.52)
                lines(temperature(now.celsius), "\(temperature(now.high)) / \(temperature(now.low))")
            }
        } else {
            lines(
                isPublic ? "Weather" : settings.city?.name ?? "Weather",
                settings.city == nil ? "Choose a city" : "No forecast yet")
        }
    }

    private var stats: some View {
        HStack(spacing: unit * 0.12) {
            gauge("CPU", cpu, "cpu")
            gauge("RAM", center.memory, "memorychip")
            if let battery = center.battery {
                gauge(
                    "BAT", battery.level, battery.isCharging ? "bolt.fill" : "battery.75percent",
                    isBad: battery.level < 0.2)
            }
        }
    }

    private func gauge(_ name: String, _ value: Double?, _ symbol: String, isBad: Bool? = nil) -> some View {
        let isBad = isBad ?? ((value ?? 0) > 0.85)
        let tint = isBad ? Theme.warning.color : theme.fill.color
        return VStack(spacing: unit * 0.04) {
            ZStack {
                Circle().stroke(theme.labelText.color.opacity(0.18), lineWidth: unit * 0.07)
                Circle().trim(from: 0, to: value ?? 0)
                    .stroke(tint, style: StrokeStyle(lineWidth: unit * 0.07, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value.map { String(Int(($0 * 100).rounded())) } ?? "–")
                    .font(.system(size: unit * 0.18, weight: .bold, design: design))
            }
            .frame(width: unit * 0.52, height: unit * 0.52)
            HStack(spacing: 1) {
                Image(systemName: symbol)
                Text(name)
            }
            .font(.system(size: unit * 0.12, weight: .semibold, design: design)).opacity(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private var timer: some View {
        let left = center.timer.remaining(at: WidgetCenter.clock)
        let isDone = left == 0
        return HStack(spacing: unit * 0.12) {
            ZStack {
                Circle().stroke(theme.labelText.color.opacity(0.18), lineWidth: unit * 0.08)
                Circle().trim(from: 0, to: isDone ? 1 : left / center.timer.duration)
                    .stroke(
                        isDone ? Theme.warning.color : theme.fill.color,
                        style: StrokeStyle(lineWidth: unit * 0.08, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Image(systemName: isDone ? "bell.fill" : center.timer.isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: unit * 0.2))
            }
            .frame(width: unit * 0.58, height: unit * 0.58)
            Text(isDone ? "Done" : Countdown.label(left))
                .font(.system(size: unit * 0.3, weight: .semibold, design: design)).monospacedDigit()
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The words a screen reader says.
    static func summary(_ kind: WidgetKind, _ center: WidgetCenter) -> String {
        switch kind {
        case .music: center.track.map { "\($0.title), \($0.artist)" } ?? kind.name
        case .meeting: center.meeting.map { "\($0.title), \($0.countdown(at: Date()))" } ?? kind.name
        case .reminders: center.reminders.first.map { "Reminder: \($0.title), \(due($0))" } ?? kind.name
        case .weather: center.weather.map { "\($0.summary), \(temperature($0.celsius))" } ?? kind.name
        case .stats, .timer: kind.name
        }
    }
}
