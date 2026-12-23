import Testing
import TideCore

@Test func springArrivesWithoutOvershooting() {
    var spring = Spring(0)
    spring.target = 100
    var last = 0.0
    for _ in 0..<240 {
        spring.step(1.0 / 120)
        #expect(spring.value >= last - 0.001 && spring.value <= 100.001)
        last = spring.value
    }
    #expect(spring.isSettled)
}

@Test func springLooksTheSameAtAnyFrameRate() {
    var slow = Spring(0)
    var fast = Spring(0)
    slow.target = 100
    fast.target = 100
    for _ in 0..<6 { slow.step(1.0 / 60) }
    for _ in 0..<12 { fast.step(1.0 / 120) }
    #expect(abs(slow.value - fast.value) < 0.0001)
}

@Test func magnifierKeepsThePointerStillAndNeverCrossesIcons() {
    let magnifier = Magnifier(pointer: 200, radius: 140, boost: 0.6)
    #expect(magnifier.position(of: 200) == 200)
    #expect(magnifier.scale(at: 200) == 1.6)
    #expect(magnifier.scale(at: 400) == 1)
    var last = magnifier.position(of: 0)
    for step in 1...400 {
        let next = magnifier.position(of: Double(step))
        #expect(next - last >= 0.999 && next - last <= 1.601)
        last = next
    }
}

@Test func iconsShrinkToFitTheScreen() {
    #expect(fittingIconSize(wanted: 54, units: 10, magnification: 1.5, available: 1400) == 54)
    #expect(fittingIconSize(wanted: 54, units: 60, magnification: 1.5, available: 1400) < 25)
}

@Test func dockSitsAtTheEdgeWhenItReplacesApples() {
    // macOS was seen to keep 94 points reserved after its Dock was hidden.
    #expect(dockBottom(reserved: 94, replacesAppleDock: true) == 0)
    #expect(dockBottom(reserved: 94, replacesAppleDock: false) == 94)
    #expect(dockBottom(reserved: 4, replacesAppleDock: false) == 0)
}
