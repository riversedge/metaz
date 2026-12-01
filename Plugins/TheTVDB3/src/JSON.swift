import Foundation

struct DataJSON<T: Decodable>: Decodable {
    let status: String
    let data: T
    let links: LinksJSON?
}
struct LinksJSON: Decodable { let next: String? }
struct LoginJSON: Decodable { let token: String }
struct SearchResultJSON: Decodable {
    let tvdb_id: String
    let name: String?
    let aliases: [String]?
    let translations: [String: String]?
    let year: String?
}
struct NameJSON: Decodable { let name: String? }
struct ContentRatingJSON: Decodable {
    let name: String?
    let country: String?
    let contentType: String?
}
struct RemoteIDJSON: Decodable { let id: String?; let sourceName: String? }
struct CharacterJSON: Decodable {
    let peopleType: String?
    let personName: String?
}
struct ArtworkJSON: Decodable {
    let image: String?
    let type: Int?
    let seasonId: Int64?
    let score: Double?
}
struct SeasonJSON: Decodable {
    let id: Int64
    let number: Int?
    let type: SeasonTypeJSON?
}
struct SeasonTypeJSON: Decodable { let type: String? }
struct SeriesJSON: Decodable {
    let id: Int64
    let name: String?
    let slug: String?
    let overview: String?
    let image: String?
    let originalNetwork: NameJSON?
    let genres: [NameJSON]?
    let characters: [CharacterJSON]?
    let remoteIds: [RemoteIDJSON]?
    let contentRatings: [ContentRatingJSON]?
    let artworks: [ArtworkJSON]?
    let seasons: [SeasonJSON]?
}
struct EpisodesJSON: Decodable { let episodes: [EpisodeJSON] }
struct EpisodeJSON: Decodable {
    let id: Int64
    let name: String?
    let overview: String?
    let aired: String?
    let seasonNumber: Int?
    let number: Int?
    let productionCode: String?
    let remoteIds: [RemoteIDJSON]?
    let characters: [CharacterJSON]?
    let contentRatings: [ContentRatingJSON]?
}
