import Foundation

/// The "why is it slow" lines the menu bar shows. Only causes that are true right now appear.
public enum MenuBarSummary {
    public static func warnings(
        health: HealthSnapshot,
        brokenStartupItems: Int
    ) -> [String] {
        var lines = health.slowdownNotes
        if let free = health.diskFreeFraction, free < 0.10 {
            lines.append("Disk is almost full: \(Int((free * 100).rounded()))% free")
        }
        if brokenStartupItems > 0 {
            lines.append(
                "\(counted(brokenStartupItems, "startup item")) \(brokenStartupItems == 1 ? "points" : "point") to missing programs"
            )
        }
        if health.restartSuggested, let uptime = health.uptimeSummary {
            lines.append("\(uptime). A restart clears slowdowns")
        }
        return lines
    }
}
