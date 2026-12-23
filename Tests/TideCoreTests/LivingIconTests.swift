import Testing

@testable import TideCore

@Test func livingIconsCanBeTurnedOffTogetherOrOneByOne() {
    var settings = DockSettings()
    let chrome = "com.google.Chrome"
    #expect(settings.livingMotion(for: chrome) == .eye)
    #expect(settings.livingMotion(for: "com.example.unknown") == nil)
    settings.stillIcons = [chrome]
    #expect(settings.livingMotion(for: chrome) == nil)
    #expect(settings.livingMotion(for: "com.apple.finder") == .drawn)
    settings.stillIcons = []
    settings.overrides[chrome] = AppOverride()
    settings.overrides[chrome]?.stopsAnimation = true
    #expect(settings.livingMotion(for: chrome) == nil)
    settings.overrides = [:]
    settings.livingIcons = false
    #expect(settings.livingMotion(for: chrome) == nil)
}

@Test func everyLivingAppIsListedOnce() {
    #expect(Set(LivingIcon.apps.map(\.bundleID)).count == LivingIcon.apps.count)
}
