import CoreGraphics
import Foundation

enum DateKeyFormatter {
    static func string(from date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func date(from dateKey: String, calendar: Calendar = .current) -> Date? {
        let components = dateKey.split(separator: "-").compactMap { Int($0) }
        guard components.count == 3 else {
            return nil
        }

        return calendar.date(from: DateComponents(
            year: components[0],
            month: components[1],
            day: components[2]
        ))
    }
}

enum ActivityDurationFormatter {
    static func short(_ duration: TimeInterval) -> String {
        let totalMinutes = max(0, Int((duration / 60).rounded(.down)))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }

        return "\(minutes)m"
    }
}

enum ActivityMetrics {
    static func progress(value: TimeInterval, total: TimeInterval) -> CGFloat {
        guard total > 0 else {
            return 0
        }

        return min(max(CGFloat(value / total), 0), 1)
    }

    static func skeletonWidth(itemDuration: TimeInterval, totalUsage: TimeInterval, availableWidth: CGFloat) -> CGFloat {
        availableWidth * progress(value: itemDuration, total: totalUsage)
    }

    static func elapsedToday(at date: Date, calendar: Calendar = .current) -> TimeInterval {
        max(date.timeIntervalSince(calendar.startOfDay(for: date)), 1)
    }

    static func fullDayDuration(for date: Date, calendar: Calendar = .current) -> TimeInterval {
        let startOfDay = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)
            ?? startOfDay.addingTimeInterval(24 * 60 * 60)
        return max(nextDay.timeIntervalSince(startOfDay), 1)
    }
}

enum WebsiteDomainNormalizer {
    static func domain(from urlString: String?) -> String? {
        guard let urlString, urlString.isEmpty == false else {
            return nil
        }

        let prepared = urlString.contains("://") ? urlString : "https://\(urlString)"
        guard let host = URL(string: prepared)?.host?.lowercased() else {
            return nil
        }

        if host.hasPrefix("www.") {
            return String(host.dropFirst(4))
        }

        return host
    }
}

extension Date {
    static func make(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0,
        second: Int = 0,
        calendar: Calendar = .current
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }
}
