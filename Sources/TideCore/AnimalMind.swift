import Foundation

public enum Animal: String, Codable, CaseIterable, Sendable {
    case cat, tiger, leopard, elephant

    public var name: String {
        switch self {
        case .cat: "Cat"
        case .tiger: "Tiger"
        case .leopard: "Leopard"
        case .elephant: "Elephant"
        }
    }

    public var emoji: String {
        switch self {
        case .cat: "🐈"
        case .tiger: "🐅"
        case .leopard: "🐆"
        case .elephant: "🐘"
        }
    }

    /// Width in icon sizes.
    public var size: Double {
        switch self {
        case .cat: 0.7
        case .tiger: 0.88
        case .leopard: 0.82
        case .elephant: 1
        }
    }

    /// Icon sizes per second, strolling and running.
    var pace: (walk: Double, run: Double) {
        switch self {
        case .cat: (0.8, 4.5)
        case .tiger: (0.75, 4.8)
        case .leopard: (0.9, 5.5)
        case .elephant: (0.5, 2.4)
        }
    }
}

/// The animals on the Dock, in any mix, up to a small total.
public struct Herd: Codable, Equatable, Sendable {
    public static let limit = 3
    public private(set) var animals: [Animal]

    public init(_ animals: [Animal] = [.cat]) { self.animals = Array(animals.prefix(Self.limit)) }

    public init(from decoder: any Decoder) throws {
        // An edited file cannot bring in a crowd.
        self.init(try decoder.singleValueContainer().decode([Animal].self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(animals)
    }

    public var isFull: Bool { animals.count >= Self.limit }
    public func count(of animal: Animal) -> Int { animals.count { $0 == animal } }

    public mutating func add(_ animal: Animal) {
        if !isFull { animals.append(animal) }
    }

    public mutating func remove(_ animal: Animal) {
        if let index = animals.lastIndex(of: animal) { animals.remove(at: index) }
    }
}

/// A place on the Dock the animals know about.
public struct AnimalSpot: Equatable, Sendable {
    public enum Mood: Sendable { case plain, sleepy, burning }

    public let id: String
    /// Measured from the middle of the Dock.
    public let x: Double
    public let mood: Mood

    public init(id: String, x: Double, mood: Mood) {
        self.id = id
        self.x = x
        self.mood = mood
    }
}

/// Decides what a Dock animal does: strolls between icons, naps beside sleeping apps and runs from burning ones.
///
/// Distances are measured in icon sizes through `unit`, so it behaves the same in a large or small Dock.
public struct AnimalMind: Equatable, Sendable {
    public enum Act: Equatable, Sendable { case sit, walk, run, nap }

    /// How close a burning app may be before the animal bolts, in icon sizes.
    private static let comfort = 1.6

    public private(set) var x = 0.0
    public private(set) var act = Act.sit
    public private(set) var facesRight = true
    /// How long to stay before the next decision.
    public private(set) var rest = 3.0
    private let animal: Animal
    private var target = 0.0
    private var spot: AnimalSpot?

    public init(_ animal: Animal = .cat, x: Double = 0) {
        self.animal = animal
        self.x = x
    }

    /// Where it stands, or where it is heading.
    public var destination: Double { isMoving ? target : x }

    public var isMoving: Bool { act == .walk || act == .run }

    /// Moves towards the target and settles down on arrival.
    public mutating func step(_ seconds: Double, unit: Double, using random: inout some RandomNumberGenerator)
    {
        guard isMoving else { return }
        let reach = seconds * unit * (act == .run ? animal.pace.run : animal.pace.walk)
        guard abs(target - x) > reach else {
            x = target
            act = spot?.mood == .sleepy ? .nap : .sit
            rest = Double.random(in: act == .nap ? 40...80 : 18...40, using: &random)
            return
        }
        x += target > x ? reach : -reach
    }

    /// Picks something new to do once a rest is over.
    public mutating func decide(
        _ spots: [AnimalSpot], avoiding others: [Double] = [], unit: Double,
        using random: inout some RandomNumberGenerator
    ) {
        if flee(spots, avoiding: others, unit: unit) { return }
        let safe = spots.filter { place in
            place.mood != .burning && !Self.isHot(place.x, spots, unit) && abs(place.x - x) > unit / 2
                && Self.isFree(place.x, others, unit)
        }
        let sleepy = safe.filter { $0.mood == .sleepy }
        let wantsNap = !sleepy.isEmpty && Double.random(in: 0..<1, using: &random) < 0.6
        // Short strolls: every step keeps the display busy, so an animal that wanders all day costs battery.
        let near = safe.sorted { abs($0.x - x) < abs($1.x - x) }.prefix(6)
        guard let next = (wantsNap ? sleepy : Array(near)).randomElement(using: &random) else {
            act = .sit
            rest = 8
            return
        }
        // Passing a fire is no time to stroll.
        let path = min(x, next.x)...max(x, next.x)
        let passesFire = spots.contains { $0.mood == .burning && path.contains($0.x) }
        go(to: next, passesFire ? .run : .walk)
    }

    /// Someone clicked it: it runs to another icon, a little way off when there is room.
    public mutating func startle(
        _ spots: [AnimalSpot], avoiding others: [Double] = [], unit: Double,
        using random: inout some RandomNumberGenerator
    ) {
        let safe = spots.filter { place in
            place.mood != .burning && !Self.isHot(place.x, spots, unit) && abs(place.x - x) > unit / 2
        }
        let free = safe.filter { Self.isFree($0.x, others, unit) }
        let open = free.isEmpty ? safe : free
        let nearby = open.filter { (1.8...6).contains(abs($0.x - x) / unit) }
        if let next = (nearby.isEmpty ? open : nearby).randomElement(using: &random) { go(to: next, .run) }
    }

    /// Reacts at once when the Dock changes.
    public mutating func notice(_ spots: [AnimalSpot], avoiding others: [Double] = [], unit: Double) {
        stay(on: spots)
        // One that is already running looks at where it will end up, not at the fire it is passing.
        if Self.isHot(act == .run ? target : x, spots, unit) || isMoving && Self.isHot(target, spots, unit) {
            if escape(spots, avoiding: others, unit: unit) { return }
        }
        guard let old = spot else { return }
        let now = spots.first { $0.id == old.id }
        if act == .nap && (now?.mood != .sleepy || abs((now?.x ?? x) - x) > unit / 4) {
            // The app woke up, moved or closed, so the nap is over.
            act = .sit
            rest = 2
            spot = nil
        } else if isMoving {
            guard let now else {
                act = .sit
                rest = 2
                spot = nil
                return
            }
            spot = now
            target = now.x
            facesRight = target >= x
        }
    }

    /// Keeps the animal from standing in the air when the Dock gets shorter.
    public mutating func stay(on spots: [AnimalSpot]) {
        guard let left = spots.map(\.x).min(), let right = spots.map(\.x).max() else { return }
        x = min(max(x, left), right)
    }

    private static func isHot(_ x: Double, _ spots: [AnimalSpot], _ unit: Double) -> Bool {
        spots.contains { $0.mood == .burning && abs($0.x - x) < comfort * unit }
    }

    /// Two animals on one spot would hide each other.
    private static func isFree(_ x: Double, _ others: [Double], _ unit: Double) -> Bool {
        others.allSatisfy { abs($0 - x) > unit * 0.95 }
    }

    private mutating func flee(_ spots: [AnimalSpot], avoiding others: [Double], unit: Double) -> Bool {
        Self.isHot(x, spots, unit) && escape(spots, avoiding: others, unit: unit)
    }

    private mutating func escape(_ spots: [AnimalSpot], avoiding others: [Double], unit: Double) -> Bool {
        let safe = spots.filter { $0.mood != .burning && !Self.isHot($0.x, spots, unit) }
        let free = safe.filter { Self.isFree($0.x, others, unit) }
        // In a panic, sharing a spot beats burning.
        let refuge = (free.isEmpty ? safe : free).min { abs($0.x - x) < abs($1.x - x) }
        // With fire everywhere there is nowhere to run, so stay put.
        guard let refuge else { return false }
        go(to: refuge, .run)
        return true
    }

    private mutating func go(to place: AnimalSpot, _ way: Act) {
        spot = place
        target = place.x
        facesRight = target >= x
        act = way
    }
}
