import os

/// The loggers for failures that matter, so a problem leaves a trace in Console.app. Dynamic text
/// is private by default, so only program names and reasons are marked public.
public enum Log {
    private static let subsystem = "com.cpea2506.macdoctor"
    public static let commands = Logger(subsystem: subsystem, category: "commands")
    public static let admin = Logger(subsystem: subsystem, category: "admin")
    public static let trash = Logger(subsystem: subsystem, category: "trash")
}
