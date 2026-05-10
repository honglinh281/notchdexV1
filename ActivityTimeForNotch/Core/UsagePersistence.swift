import Foundation

protocol UsagePersisting {
    var storageDescription: String { get }
    func load(for dateKey: String) throws -> UsageDayRecord?
    func save(_ record: UsageDayRecord) throws
    func reset(dateKey: String) throws
    func availableDateKeys() throws -> [String]
    func pruneRecords(keepingMonthOf date: Date, calendar: Calendar) throws
}

extension UsagePersisting {
    func availableDateKeys() throws -> [String] {
        []
    }

    func pruneRecords(keepingMonthOf date: Date, calendar: Calendar = .current) throws {}
}

struct FileUsageStore: UsagePersisting {
    private let rootDirectory: URL
    private let fileManager: FileManager

    init(
        rootDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else {
            self.rootDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ActivityTimeForNotch", isDirectory: true)
        }
    }

    var storageDescription: String {
        rootDirectory.path
    }

    func load(for dateKey: String) throws -> UsageDayRecord? {
        let url = fileURL(for: dateKey)
        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(UsageDayRecord.self, from: data)
    }

    func save(_ record: UsageDayRecord) throws {
        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder.activityTime.encode(record)
        try data.write(to: fileURL(for: record.dateKey), options: .atomic)
    }

    func reset(dateKey: String) throws {
        let url = fileURL(for: dateKey)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    func availableDateKeys() throws -> [String] {
        guard fileManager.fileExists(atPath: rootDirectory.path) else {
            return []
        }

        return try fileManager.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "json" }
        .map { $0.deletingPathExtension().lastPathComponent }
        .filter { DateKeyFormatter.date(from: $0) != nil }
        .sorted()
    }

    func pruneRecords(keepingMonthOf date: Date, calendar: Calendar = .current) throws {
        let targetComponents = calendar.dateComponents([.year, .month], from: date)

        for dateKey in try availableDateKeys() {
            guard let recordDate = DateKeyFormatter.date(from: dateKey, calendar: calendar) else {
                continue
            }

            let recordComponents = calendar.dateComponents([.year, .month], from: recordDate)
            if recordComponents.year != targetComponents.year ||
                recordComponents.month != targetComponents.month {
                try reset(dateKey: dateKey)
            }
        }
    }

    private func fileURL(for dateKey: String) -> URL {
        rootDirectory.appendingPathComponent("\(dateKey).json")
    }
}

private extension JSONEncoder {
    static var activityTime: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
