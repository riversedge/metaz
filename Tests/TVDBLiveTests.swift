// Opt-in integration check. Uses the production provider code; never prints credentials or response bodies.
import Cocoa
import MetaZKit

private func summary(_ error: Error) -> String {
    if let http = error as? HTTPError { return "HTTP \(http.statusCode) at \(http.url.path)" }
    switch error {
    case DecodingError.keyNotFound(let key, let context):
        return "Missing response field: \((context.codingPath.map { $0.stringValue } + [key.stringValue]).joined(separator: "."))"
    case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context), DecodingError.dataCorrupted(let context):
        return "Unexpected response shape at \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
    default: return "Request failed (\(type(of: error))); credentials and response body omitted."
    }
}

private final class LiveRecorder: SearchProviderDelegate {
    var results = [[String: Any]]()
    var errors = [Error]()
    var onResults: (() -> Void)?
    func reportSearch(results: [[String: Any]]) { self.results += results; if !results.isEmpty { onResults?() } }
    func reportSearch(error: Error) { errors.append(error) }
    func searchFinished() {}
}

private final class LiveSearch: Search {
    // Check a single known series rather than fetching similarly named shows.
    let expectedSeriesID: String
    init(show: String, id: String, delegate: SearchProviderDelegate) {
        expectedSeriesID = id
        super.init(show: show, delegate: delegate, season: 1, episode: 1)
    }
    override func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        let response = try super.request(url, type: type)
        if url.path == "/v4/search" {
            guard let matches = response as? DataJSON<[SearchResultJSON]>,
                  matches.data.contains(where: { $0.tvdb_id == expectedSeriesID }) else {
                throw NSError(domain: "MetaZ.LiveTest", code: 1)
            }
            let narrowed: [String: Any] = ["status": "success", "data": [["tvdb_id": expectedSeriesID]]]
            return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: narrowed))
        }
        return response
    }
}

@main private struct TVDBLiveTests {
    static func main() {
        let path = CommandLine.arguments.dropFirst().first ?? "Config/ProviderKeys.local.plist"
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            guard let config = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let key = config["TVDBProjectAPIKey"] as? String, !key.isEmpty else {
                throw NSError(domain: "MetaZ.LiveTest", code: 2)
            }
            // Set only inside this process, never as a command argument or child environment.
            setenv("TVDB_API_KEY", key, 1)
            setenv("TVDB_PIN", "", 1) // Prove the licensed project key works without a subscriber PIN.
        } catch {
            fputs("Cannot read a project key from the private configuration.\n", stderr)
            exit(2)
        }
        var finished = false
        var passed = false
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                _ = try Token.shared.token()
                print("PASS: TheTVDB v4 login without a subscriber PIN.")
                for (show, id, expectedTitle) in [("Breaking Bad", "81189", "Pilot"), ("Severance", "371980", "Good News About Hell")] {
                    let recorder = LiveRecorder()
                    let search = LiveSearch(show: show, id: id, delegate: recorder)
                    try search.do_search()
                    guard recorder.errors.isEmpty else { throw recorder.errors[0] }
                    guard let result = recorder.results.first(where: { ($0[Plugin.TVDBSeriesIdTagIdent] as? Int64) == Int64(id) }),
                          result[MZTitleTagIdent] as? String == expectedTitle,
                          result[MZTVSeasonTagIdent] as? Int == 1,
                          result[MZTVEpisodeTagIdent] as? Int == 1,
                          let overview = result[MZLongDescriptionTagIdent] as? String, !overview.isEmpty,
                          result[MZDateTagIdent] is Date,
                          let posters = result[MZPictureTagIdent] as? [RemoteData], !posters.isEmpty else {
                        throw NSError(domain: "MetaZ.LiveTest", code: 3)
                    }
                    guard let poster = posters.first,
                          let bytes = try URLSession.dataSync(url: poster.url), NSImage(data: bytes) != nil else {
                        throw NSError(domain: "MetaZ.LiveTest", code: 4)
                    }
                    print("PASS: \(show) S01E01 — \(expectedTitle); episode number, description, date, and downloadable artwork.")
                }
                let recorder = LiveRecorder()
                let timeless = Search(show: "Timeless", delegate: recorder, season: 1, episode: 5, year: 2016)
                recorder.onResults = { timeless.cancel() } // Stop after the first series actually returns an episode.
                do { try timeless.do_search() } catch SearchError.Canceled {}
                guard recorder.errors.isEmpty,
                      let first = recorder.results.first,
                      first[Plugin.TVDBSeriesIdTagIdent] as? Int64 == 311713,
                      first[MZTitleTagIdent] as? String == "The Alamo",
                      first[MZRatingTagIdent] as? NSNumber == MZTag.lookup(withIdentifier: MZRatingTagIdent)?.object(from: "TV-PG") as? NSNumber else {
                    throw NSError(domain: "MetaZ.LiveTest", code: 5)
                }
                recorder.onResults = nil
                print("PASS: Timeless (2016) precedes the 2005 sports series; The Alamo has TV-PG content rating.")
                DispatchQueue.main.async { passed = true; finished = true }
            } catch {
                fputs("FAIL: \(summary(error))\n", stderr)
                DispatchQueue.main.async { finished = true }
            }
        }
        // RemoteData posts its loading notifications to the main queue.
        let deadline = Date().addingTimeInterval(180)
        while !finished && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
        guard finished && passed else { exit(1) }
        print("Live provider checks passed. No credential, bearer token, or response body was logged.")
    }
}
