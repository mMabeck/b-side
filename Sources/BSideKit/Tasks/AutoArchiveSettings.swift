import Foundation

public enum AutoArchiveSettings {
    public static let daysKey = "settings.tasks.autoArchiveDays"
    public static let dayOptions = [0, 1, 3, 7, 14, 30]

    public static func label(forDays days: Int) -> String {
        switch days {
        case 0: "Never"
        case 1: "1 day"
        default: "\(days) days"
        }
    }
}
