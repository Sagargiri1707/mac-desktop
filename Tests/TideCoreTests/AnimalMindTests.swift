import Foundation
import Testing
import TideCore

private let unit = 60.0

/// Repeatable luck.
private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 31)
    }
}

private func dock(sleepy: Set<Int> = [], burning: Set<Int> = []) -> [AnimalSpot] {
    (0..<10).map { index in
        let mood: AnimalSpot.Mood =
            burning.contains(index) ? .burning : sleepy.contains(index) ? .sleepy : .plain
        return AnimalSpot(id: "\(index)", x: (Double(index) - 4.5) * unit, mood: mood)
    }
}

private func arrive(_ cat: inout AnimalMind, _ dice: inout Dice) {
    for _ in 0..<5000 where cat.isMoving { cat.step(1.0 / 60, unit: unit, using: &dice) }
}

@Test(arguments: 1...20) func theCatStrollsBetweenIconsAndRests(seed: UInt64) {
    var (cat, dice) = (AnimalMind(), Dice(state: seed))
    cat.decide(dock(), unit: unit, using: &dice)
    #expect(cat.act == .walk)
    arrive(&cat, &dice)
    #expect(cat.act == .sit && cat.rest >= 18)
    #expect(dock().contains { $0.x == cat.x })
}

@Test func theCatNapsBesideSleepingAppsUntilTheyWake() {
    var dice = Dice(state: 4)
    var cat = AnimalMind()
    for _ in 0..<40 where cat.act != .nap {
        cat.decide(dock(sleepy: [7]), unit: unit, using: &dice)
        arrive(&cat, &dice)
    }
    #expect(cat.act == .nap && cat.x == 2.5 * unit)
    cat.notice(dock(sleepy: [7]), unit: unit)
    #expect(cat.act == .nap)
    cat.notice(dock(), unit: unit)
    #expect(cat.act == .sit)
}

@Test(arguments: 1...20) func theCatRunsFromFireAndNeverSettlesBesideIt(seed: UInt64) {
    var (cat, dice) = (AnimalMind(x: 0.5 * unit), Dice(state: seed))
    let hot = dock(burning: [5])
    cat.notice(hot, unit: unit)
    #expect(cat.act == .run)
    for _ in 0..<10 {
        arrive(&cat, &dice)
        #expect(abs(cat.x - 0.5 * unit) >= 1.6 * unit)
        cat.decide(hot, unit: unit, using: &dice)
    }
}

@Test func theCatCopesWithAnEmptyOrBurningDock() {
    var (cat, dice) = (AnimalMind(), Dice(state: 1))
    cat.decide([], unit: unit, using: &dice)
    #expect(cat.act == .sit)
    let inferno = dock(burning: Set(0..<10))
    cat.notice(inferno, unit: unit)
    cat.decide(inferno, unit: unit, using: &dice)
    #expect(cat.act == .sit)
}

@Test func aHerdMixesAnimalsButNeverGrowsPastThree() throws {
    var herd = Herd([.elephant])
    herd.add(.elephant)
    herd.add(.tiger)
    #expect(herd.isFull)
    herd.add(.elephant)
    #expect(herd.count(of: .elephant) == 2 && herd.count(of: .tiger) == 1)
    herd.remove(.elephant)
    herd.remove(.leopard)
    #expect(herd.animals == [.elephant, .tiger])
    let crowd = Data(#"["elephant","elephant","elephant","elephant"]"#.utf8)
    #expect(try JSONDecoder().decode(Herd.self, from: crowd).animals.count == 3)
}

@Test(arguments: 1...20) func animalsDoNotSettleOnTheSameSpot(seed: UInt64) {
    var dice = Dice(state: seed)
    var herd = [AnimalMind(.tiger, x: -60), AnimalMind(.elephant), AnimalMind(.elephant, x: 60)]
    for round in 0..<30 {
        let me = round % 3
        let others = herd.indices.filter { $0 != me }.map { herd[$0].destination }
        herd[me].decide(dock(sleepy: [2, 7]), avoiding: others, unit: unit, using: &dice)
        #expect(others.allSatisfy { abs($0 - herd[me].destination) >= unit })
        arrive(&herd[me], &dice)
    }
}

@Test func theCatStaysOnADockThatShrinks() {
    var cat = AnimalMind(x: 500)
    cat.notice(dock(), unit: unit)
    #expect(cat.x == 4.5 * unit)
}

@Test(arguments: 1...20) func aClickedAnimalRunsToAnotherFreeIcon(seed: UInt64) {
    var (cat, dice) = (AnimalMind(x: 0.5 * unit), Dice(state: seed))
    let others = [-1.5 * unit]
    cat.startle(dock(burning: [9]), avoiding: others, unit: unit, using: &dice)
    #expect(cat.act == .run)
    arrive(&cat, &dice)
    #expect(abs(cat.x - 0.5 * unit) >= 1.8 * unit && cat.x != others[0])
    #expect(abs(cat.x - 4.5 * unit) >= 1.6 * unit)
}

@Test func aClickWithNowhereToGoIsHarmless() {
    var (cat, dice) = (AnimalMind(), Dice(state: 1))
    cat.startle([], unit: unit, using: &dice)
    #expect(cat.act == .sit)
}

@Test func anAnimalTurnsAwayWhenItsDestinationCatchesFire() {
    var (cat, dice) = (AnimalMind(x: -4.5 * unit), Dice(state: 3))
    cat.startle(dock(), unit: unit, using: &dice)
    let index = Int((cat.destination / unit + 4.5).rounded())
    cat.notice(dock(burning: [index]), unit: unit)
    arrive(&cat, &dice)
    #expect(abs(cat.x - (Double(index) - 4.5) * unit) >= 1.6 * unit)
}
