import Foundation

/// What the Mac tells the dongle, as the dongle's Host screen shows it.
public struct HostState: Equatable, Sendable {
    /// Seconds since 1970, and the Mac's offset from UTC in seconds.
    public var unixTime: Int
    public var utcOffset: Int
    /// 0-100; nil when the output has no volume (or none could be read).
    public var volume: Int?
    public var muted: Bool
    public var app: String?
    /// The input source, short ("BRITISH", "US"): see `HostText.inputSource`.
    public var input: String?
    public var mic: Bool
    public var camera: Bool
    /// The Mac's own battery, 0-100; nil for a Mac without one.
    public var battery: Int?
    public var charging: Bool

    public init(
        unixTime: Int, utcOffset: Int, volume: Int? = nil, muted: Bool = false, app: String? = nil,
        input: String? = nil, mic: Bool = false, camera: Bool = false, battery: Int? = nil, charging: Bool = false
    ) {
        self.unixTime = unixTime
        self.utcOffset = utcOffset
        self.volume = volume
        self.muted = muted
        self.app = app
        self.input = input
        self.mic = mic
        self.camera = camera
        self.battery = battery
        self.charging = charging
    }
}

/// The lines the dongle reads (zmk-config's src/dongle_host_feed.c): a
/// letter, then its fields, separated by spaces. The dongle ignores lines
/// it doesn't know, so new ones can be added here first.
public enum FeedLines {
    /// The longest an app name or input source the dongle keeps.
    public static let appLength = 15
    public static let inputLength = 7

    /// Every line for `state`.
    public static func all(_ state: HostState) -> [String] {
        [
            "T \(state.unixTime) \(state.utcOffset)",
            "V \(state.volume.map { String(min(max($0, 0), 100)) } ?? "-") \(flag(state.muted))",
            "A \(HostText.screen(state.app ?? "", length: appLength))",
            "I \(HostText.screen(state.input ?? "", length: inputLength))",
            "M \(flag(state.mic)) \(flag(state.camera))",
            "B \(state.battery.map { String(min(max($0, 0), 100)) } ?? "-") \(flag(state.charging))",
        ]
    }

    /// What to send now: the time always (it is the heartbeat), the rest
    /// when it changed since `previous`, or all of it when `everything`
    /// (now and then, so a dongle that restarted catches up).
    public static func changes(from previous: HostState?, to state: HostState, everything: Bool) -> [String] {
        let now = all(state)
        guard let previous, !everything else { return now }
        let before = all(previous)
        return [now[0]] + zip(now.dropFirst(), before.dropFirst()).filter { $0 != $1 }.map(\.0)
    }

    private static func flag(_ on: Bool) -> String { on ? "1" : "0" }
}

public enum HostText {
    /// Text the dongle can draw: accents taken off, anything else outside
    /// printable ASCII as "?", no line breaks, at most `length` characters.
    public static func screen(_ text: String, length: Int) -> String {
        let plain = text.applyingTransform(.stripDiacritics, reverse: false) ?? text
        let ascii = plain.unicodeScalars.map { scalar -> Character in
            scalar.value >= 0x20 && scalar.value <= 0x7e ? Character(scalar) : "?"
        }
        let trimmed = String(ascii).trimmingCharacters(in: .whitespaces)
        return String(trimmed.prefix(length)).trimmingCharacters(in: .whitespaces)
    }

    /// An input source's ID as a short name: "com.apple.keylayout.British"
    /// -> "BRITISH", "com.apple.keylayout.US" -> "US",
    /// "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese" -> "JAPANESE".
    public static func inputSource(id: String) -> String {
        let last = id.split(separator: ".").last.map(String.init) ?? id
        let words = last.replacingOccurrences(of: "-", with: " ")
        return screen(words.uppercased(), length: FeedLines.inputLength)
    }
}
