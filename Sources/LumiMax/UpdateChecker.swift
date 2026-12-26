import Combine
import Foundation

/// Checks GitHub Releases for a newer LumiMax version.
///
/// Privacy: this makes one anonymous HTTPS GET to the public GitHub API,
/// at most once every 24 hours (or when the user presses "Buscar actualizaciones").
/// It sends no accounts, identifiers, cookies or telemetry. The session is ephemeral
/// and nothing is cached on disk.
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    /// Version of the running app, read from Info.plist.
    static let currentVersion: String = {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }()

    /// Latest public release of the repository (GitHub skips drafts and pre-releases).
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/ivorsuarez/LumiMax/releases/latest")!

    @Published private(set) var availableVersion: String?
    @Published private(set) var availableURL: URL?
    @Published private(set) var isChecking = false
    @Published private(set) var manualMessage: String?

    private let defaults = UserDefaults.standard
    private let checkInterval: TimeInterval = 24 * 60 * 60

    private enum Keys {
        static let lastCheck = "updateLastCheck"
        static let skippedVersion = "updateSkippedVersion"
        static let availableVersion = "updateAvailableVersion"
        static let availableURL = "updateAvailableURL"
    }

    private struct Release: Decodable {
        let tagName: String
        let htmlURL: URL

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }

    private enum FetchResult {
        case success(version: String, url: URL)
        case failure
    }

    private init() {
        restoreCachedAvailability()
    }

    // MARK: Automatic check

    /// Call once at launch. Queries GitHub at most once every 24 hours.
    func checkIfDue() {
        if let last = defaults.object(forKey: Keys.lastCheck) as? Date,
           Date().timeIntervalSince(last) < checkInterval {
            restoreCachedAvailability()
            return
        }
        startCheck(userInitiated: false)
    }

    /// Manual check from the panel.
    func checkNow() {
        guard !isChecking else { return }
        startCheck(userInitiated: true)
    }

    // MARK: Actions

    /// Hides the notice for this version on future launches.
    func skipAvailable() {
        guard let version = availableVersion else { return }
        defaults.set(version, forKey: Keys.skippedVersion)
        clearAvailable()
        manualMessage = nil
    }

    /// Dev helper for README screenshots (`--panel-preview --fake-update`).
    func previewSimulateUpdate(version: String = "1.2.0") {
        availableVersion = version
        availableURL = URL(string: "https://github.com/ivorsuarez/LumiMax/releases/latest")
        manualMessage = nil
    }

    // MARK: CLI diagnostics

    /// `LumiMax --check-updates [currentVersion]`
    func runCLI(currentVersionOverride: String?, completion: @escaping () -> Void) {
        let current = currentVersionOverride ?? Self.currentVersion

        func report(_ line: String) {
            print(line)
            fflush(stdout)
        }

        report("LumiMax update check")
        report("  current: v\(current)")

        fetchLatest(currentVersion: current) { result in
            switch result {
            case .success(let version, let url):
                report("  latest:  v\(version) (\(url.absoluteString))")
                if Self.compare(version, current) == .orderedDescending {
                    report("  result:  update available -> v\(version)")
                } else {
                    report("  result:  up to date")
                }
            case .failure:
                report("  latest:  (no se pudo consultar GitHub)")
                report("  result:  check failed")
            }
            completion()
        }
    }

    // MARK: Core

    private func startCheck(userInitiated: Bool) {
        guard !isChecking else { return }
        isChecking = true
        if userInitiated { manualMessage = nil }
        let current = Self.currentVersion

        fetchLatest(currentVersion: current) { [weak self] result in
            guard let self else { return }
            self.isChecking = false
            self.defaults.set(Date(), forKey: Keys.lastCheck)

            switch result {
            case .failure:
                self.manualMessage = userInitiated ? "No se pudo comprobar la versión. Revisa tu conexión." : nil

            case .success(let version, let url):
                if Self.compare(version, current) == .orderedDescending {
                    if version == self.skippedVersion {
                        self.clearAvailable()
                        self.manualMessage = userInitiated
                            ? "Hay una versión nueva (v\(version)), marcada como omitida."
                            : nil
                    } else {
                        self.setAvailable(version: version, url: url)
                        self.manualMessage = nil
                    }
                } else {
                    self.clearAvailable()
                    if userInitiated {
                        self.manualMessage = "Ya tienes la última versión (v\(current))."
                    }
                }
            }
        }
    }

    private func fetchLatest(currentVersion: String, completion: @escaping (FetchResult) -> Void) {
        var request = URLRequest(url: Self.latestReleaseAPI)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LumiMax/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData

        let session = URLSession(configuration: config)
        session.dataTask(with: request) { data, response, error in
            defer { session.finishTasksAndInvalidate() }
            guard error == nil,
                  let data,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let release = try? JSONDecoder().decode(Release.self, from: data) else {
                DispatchQueue.main.async { completion(.failure) }
                return
            }
            let version = Self.normalizedVersion(release.tagName)
            guard !version.isEmpty else {
                DispatchQueue.main.async { completion(.failure) }
                return
            }
            DispatchQueue.main.async { completion(.success(version: version, url: release.htmlURL)) }
        }.resume()
    }

    // MARK: Persistence

    private var skippedVersion: String? {
        defaults.string(forKey: Keys.skippedVersion)
    }

    private func setAvailable(version: String, url: URL) {
        availableVersion = version
        availableURL = url
        defaults.set(version, forKey: Keys.availableVersion)
        defaults.set(url.absoluteString, forKey: Keys.availableURL)
    }

    private func clearAvailable() {
        availableVersion = nil
        availableURL = nil
        defaults.removeObject(forKey: Keys.availableVersion)
        defaults.removeObject(forKey: Keys.availableURL)
    }

    private func restoreCachedAvailability() {
        guard availableVersion == nil else { return }
        guard let version = defaults.string(forKey: Keys.availableVersion),
              let urlString = defaults.string(forKey: Keys.availableURL),
              let url = URL(string: urlString) else { return }

        if Self.compare(version, Self.currentVersion) == .orderedDescending,
           version != skippedVersion {
            availableVersion = version
            availableURL = url
        } else {
            clearAvailable()
        }
    }

    // MARK: Version comparison

    static func normalizedVersion(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        return value
    }

    /// Numeric comparison of dotted versions: "1.10.0" > "1.9.3".
    /// Build or pre-release suffixes after "-" are ignored.
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        func parts(_ raw: String) -> [Int] {
            let normalized = normalizedVersion(raw)
            let core = normalized.split(separator: "-", maxSplits: 1).first.map(String.init) ?? normalized
            let numbers = core.split(separator: ".").map { component -> Int in
                let digits = component.prefix { $0.isNumber }
                return Int(digits) ?? 0
            }
            return numbers.isEmpty ? [0] : numbers
        }

        let left = parts(a)
        let right = parts(b)
        let count = max(left.count, right.count)
        for i in 0..<count {
            let l = i < left.count ? left[i] : 0
            let r = i < right.count ? right[i] : 0
            if l != r {
                return l < r ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }
}
