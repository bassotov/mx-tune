/// The remapped buttons that are down, and what each was pressed as, so every press posted gets
/// exactly one release. Turns the mouse's "these are held now" reports into presses and releases.
struct HeldButtons {
    enum Change: Equatable {
        case down(UInt16, Action)
        case up(UInt16, Action)
    }

    private var pressed: [UInt16: Action] = [:]
    /// Off from the moment MX Tune starts handing the mouse back. The mouse still reports while its
    /// buttons are handed back one by one, and a press taken then would never get its release.
    private(set) var isListening = true

    /// `action` says what a newly held control does, or nil for one MX Tune doesn't know.
    mutating func report(_ held: Set<UInt16>, action: (UInt16) -> Action?) -> [Change] {
        guard isListening else { return [] }
        var changes: [Change] = []
        for cid in held.sorted() where pressed[cid] == nil {
            guard let action = action(cid) else { continue }
            pressed[cid] = action
            changes.append(.down(cid, action))
        }
        for (cid, action) in pressed where !held.contains(cid) {
            pressed[cid] = nil
            changes.append(.up(cid, action))
        }
        return changes
    }

    /// Lets go of everything. The mouse went away; it may come back.
    mutating func releaseAll() -> [Action] {
        defer { pressed.removeAll() }
        return Array(pressed.values)
    }

    /// Lets go of everything and takes no more presses until `startListening`.
    mutating func stopListening() -> [Action] {
        isListening = false
        return releaseAll()
    }

    mutating func startListening() { isListening = true }
}
