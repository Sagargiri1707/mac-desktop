import Foundation

/// Turns the badge an app sets into the text Tide shows. Nil means nothing unread.
public func badgeText(from label: String?) -> String? {
    guard let label else { return nil }
    let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, text != "0" else { return nil }
    if let number = Int(text.filter { $0 != "," && $0 != "." }), text.first?.isNumber == true {
        return number > 99 ? "99+" : String(number)
    }
    return text.count > 4 ? "•" : text
}
