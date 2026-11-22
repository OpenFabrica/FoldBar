import Foundation
import CoreGraphics

/// AppKit can relocate the status item while changing its width. The pointer
/// that opened it remains inside until the user actually moves away.
struct HoverRegion {
    private(set) var active = false
    private var enteredAt: TimeInterval?
    private var entryFrame = CGRect.null
    private var lastInsidePoint: CGPoint?
    private var leftAt: TimeInterval?
    private var exitPoint: CGPoint?

    mutating func update(pointer: CGPoint, item: CGRect, overPanel: Bool, pinned: Bool,
                         now: TimeInterval, openDelay: TimeInterval, closeDelay: TimeInterval) -> Bool {
        let inside = item.contains(pointer)
        if active {
            if inside || entryFrame.contains(pointer) {
                leftAt = nil
                lastInsidePoint = pointer
            } else if overPanel || pinned || pointer == lastInsidePoint {
                leftAt = nil
            } else if now - (leftAt ?? now) >= closeDelay {
                self = HoverRegion()
                exitPoint = pointer
            } else if leftAt == nil { leftAt = now }
        } else if inside && pointer != exitPoint {
            if enteredAt == nil {
                enteredAt = now
                entryFrame = item
            }
            if now - (enteredAt ?? now) >= openDelay {
                active = true
                lastInsidePoint = pointer
            }
        } else {
            enteredAt = nil
            if !inside && pointer != exitPoint { exitPoint = nil }
        }
        return active
    }
}
