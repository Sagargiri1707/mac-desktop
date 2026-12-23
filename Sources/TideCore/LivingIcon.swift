/// Apps whose icons come alive, and how each one moves.
public enum LivingIcon {
    public enum Motion: Equatable, Sendable {
        /// Tide draws the icon itself, to show something real.
        case drawn
        /// The middle looks at the pointer while the ring around it turns.
        case eye
        /// Points at the pointer.
        case compass
        /// Tips towards the pointer, turns once when pointed at and keeps turning while the app works.
        case spin
        /// Leans towards the pointer and jumps when pointed at.
        case lean
        /// Rings like a phone.
        case ring
        /// Dances while music plays.
        case dance
        /// Rocks like a boat.
        case bob
        /// Leans, with a blinking text cursor.
        case caret
    }

    public struct App: Equatable, Sendable {
        public let bundleID: String
        public let name: String
        public let motion: Motion
    }

    public static let apps: [App] = [
        App(bundleID: "com.apple.finder", name: "Finder", motion: .drawn),
        App(bundleID: "com.apple.iCal", name: "Calendar", motion: .drawn),
        App(bundleID: "com.apple.clock", name: "Clock", motion: .drawn),
        App(bundleID: "com.apple.ActivityMonitor", name: "Activity Monitor", motion: .drawn),
        App(bundleID: "com.spotify.client", name: "Spotify", motion: .drawn),
        App(bundleID: "com.google.Chrome", name: "Google Chrome", motion: .eye),
        App(bundleID: "com.apple.Safari", name: "Safari", motion: .compass),
        App(bundleID: "com.anthropic.claudefordesktop", name: "Claude", motion: .spin),
        App(bundleID: "com.openai.codex", name: "ChatGPT", motion: .spin),
        App(bundleID: "com.openai.chat", name: "ChatGPT", motion: .spin),
        App(bundleID: "com.tinyspeck.slackmacgap", name: "Slack", motion: .spin),
        App(bundleID: "com.apple.Photos", name: "Photos", motion: .spin),
        App(bundleID: "com.microsoft.VSCode", name: "Visual Studio Code", motion: .lean),
        App(bundleID: "com.todesktop.230313mzl4w4u92", name: "Cursor", motion: .lean),
        App(bundleID: "com.postmanlabs.mac", name: "Postman", motion: .lean),
        App(bundleID: "com.figma.Desktop", name: "Figma", motion: .lean),
        App(bundleID: "notion.id", name: "Notion", motion: .lean),
        App(bundleID: "ru.keepcoder.Telegram", name: "Telegram", motion: .lean),
        App(bundleID: "com.googlecode.iterm2", name: "iTerm", motion: .caret),
        App(bundleID: "net.whatsapp.WhatsApp", name: "WhatsApp", motion: .ring),
        App(bundleID: "com.apple.MobileSMS", name: "Messages", motion: .ring),
        App(bundleID: "com.apple.mobilephone", name: "Phone", motion: .ring),
        App(bundleID: "com.apple.FaceTime", name: "FaceTime", motion: .ring),
        App(bundleID: "com.apple.mail", name: "Mail", motion: .ring),
        App(bundleID: "com.hnc.Discord", name: "Discord", motion: .ring),
        App(bundleID: "us.zoom.xos", name: "Zoom", motion: .ring),
        App(bundleID: "com.microsoft.teams2", name: "Microsoft Teams", motion: .ring),
        App(bundleID: "com.apple.Music", name: "Music", motion: .dance),
        App(bundleID: "com.docker.docker", name: "Docker", motion: .bob),
    ]

    private static let motions = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleID, $0.motion) })

    public static func motion(of bundleID: String) -> Motion? { motions[bundleID] }
}
