import Foundation
import Testing
import TideCore

@Test(arguments: Theme.all) func memoryLabelsAreReadableOnAnyWallpaper(theme: Theme) {
    for wallpaper in [RGBA(0, 0, 0), RGBA(1, 1, 1)] {
        let dock = theme.background.over(wallpaper)
        let label = theme.labelBackground.over(dock)
        #expect(theme.labelText.contrast(with: label) >= 4.5)
    }
}

@Test func artForTheWholeDockReplacesTheThemesMaterialButNotAnAppsOwnStyle() {
    let drawn = IconStyle.resolved(custom: nil, dockArt: .pencil, themeMaterial: .gold)
    #expect(drawn.art == .pencil && drawn.material == nil)
    var custom = IconStyle()
    custom.material = .ice
    #expect(IconStyle.resolved(custom: custom, dockArt: .pencil, themeMaterial: .gold) == custom)
}

@Test func anAppsOwnStyleWinsOverTheTheme() {
    var custom = IconStyle()
    custom.brightness = 0.2
    #expect(IconStyle.resolved(custom: custom, themeMaterial: .gold) == custom)
    #expect(IconStyle.resolved(custom: nil, themeMaterial: .gold).material == .gold)
    custom.keepsOriginal = true
    #expect(IconStyle.resolved(custom: custom, themeMaterial: .gold) == IconStyle())
}

@Test func settingsSavedWithARemovedThemeStillOpen() throws {
    func read(_ name: String) throws -> ThemeID? {
        try JSONDecoder().decode([ThemeID?].self, from: Data("[\"\(name)\"]".utf8))[0]
    }
    #expect(try read("dew") == .clear)
    #expect(try read("voltage") == .arcade)
    #expect(try read("something new") == .clear)
    #expect(try read("velvet") == .velvet)
}

@Test func thereAreTenThemesWithTheirOwnNames() {
    #expect(Set(Theme.all.map(\.name)).count == 10)
}
