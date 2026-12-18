import Foundation

/// Keeps the weather card's timings in a file when a UI test launches the app
/// with `-recordWeatherTimings`, so `Scripts/measure_weather.sh --screen` can
/// read them from an iPhone, whose system log needs administrator rights to
/// collect. Ordinary launches write nothing, and each recording launch starts
/// the file afresh, because an iPhone keeps the app between test runs.
@MainActor
enum WeatherTimingRecord {
    static let launchArgument = "-recordWeatherTimings"
    static let file = URL.cachesDirectory.appending(path: "weather-timings.log")
    private static let isRecording = ProcessInfo.processInfo.arguments.contains(launchArgument)
    private static var hasStarted = false

    static func append(_ line: String) {
        guard self.isRecording, let data = "\(line)\n".data(using: .utf8) else { return }
        if !self.hasStarted {
            self.hasStarted = true
            try? data.write(to: self.file, options: .atomic)
        } else if let handle = try? FileHandle(forWritingTo: self.file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: self.file)
        }
    }
}
