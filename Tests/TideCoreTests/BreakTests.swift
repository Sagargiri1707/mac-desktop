import Foundation
import Testing

@testable import TideCore

private let water = BreakReminder(name: "Water", emoji: "💧", minutes: 15, isOn: true)
private let stand = BreakReminder(name: "Stand", emoji: "🧍", minutes: 30, isOn: true)

/// Ticks every 15 seconds and lists the minutes at which something was due.
private func run(_ clock: inout BreakClock, _ breaks: [BreakReminder], from: Int, to: Int, idle: Double = 0)
    -> [String]
{
    stride(from: from * 60, through: to * 60, by: 15).flatMap { second in
        clock.tick(breaks, now: Double(second), idle: idle).map { "\($0.name) \(second / 60)" }
    }
}

@Test func breaksComeBackAtTheirOwnPaceAndTogetherWhenTheyMeet() {
    var clock = BreakClock()
    #expect(
        run(&clock, [water, stand], from: 0, to: 45) == ["Water 15", "Water 30", "Stand 30", "Water 45"])
}

@Test func breaksThatAreOffStaySilent() {
    var clock = BreakClock()
    #expect(run(&clock, BreakReminder.presets, from: 0, to: 120).isEmpty)
}

@Test func timeAwayStartsBreaksOver() {
    var clock = BreakClock()
    #expect(run(&clock, [water], from: 0, to: 14).isEmpty)
    #expect(run(&clock, [water], from: 15, to: 20, idle: 400).isEmpty)
    #expect(run(&clock, [water], from: 21, to: 34).isEmpty)
    #expect(run(&clock, [water], from: 35, to: 36) == ["Water 35"])
    // The Mac slept for an hour.
    #expect(run(&clock, [water], from: 96, to: 110).isEmpty)
}

@Test func snoozingAndChangingTheLengthMoveABreak() {
    var clock = BreakClock()
    #expect(run(&clock, [water], from: 0, to: 15) == ["Water 15"])
    clock.snooze([water], now: 900)
    #expect(run(&clock, [water], from: 15, to: 34) == ["Water 20"])
    var short = water
    short.minutes = 5
    #expect(run(&clock, [short], from: 34, to: 39) == ["Water 39"])
}
