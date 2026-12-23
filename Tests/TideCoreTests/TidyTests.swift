import Testing
import TideCore

private func app(_ id: String) -> PinnedItem { PinnedItem(.app(bundleID: id, path: "/\(id)")) }

@Test func tidyGroupsAppsAndKeepsTheirOrder() {
    let groups: [String: AppGroup] = ["code": .development, "slack": .communication, "term": .development]
    let folder = PinnedItem(.folder(path: "/f"))
    let items = [app("code"), folder, PinnedItem(.spacer), app("mystery"), app("slack"), app("term")]
    let result = tidied(items) { id, _ in groups[id] ?? .other }
    #expect(
        result.map { $0.bundleID ?? ($0.kind == .spacer ? "|" : "folder") }
            == ["slack", "|", "code", "term", "|", "mystery", "|", "folder"])
    #expect(Set(result.map(\.id)).count == result.count)
}

@Test func categoriesMapToGroups() {
    #expect(AppGroup(category: "public.app-category.developer-tools") == .development)
    #expect(AppGroup(category: "public.app-category.puzzle-games") == .games)
    #expect(AppGroup(category: nil) == .other)
    #expect(AppGroup(category: "public.app-category.unheard-of") == .other)
}
