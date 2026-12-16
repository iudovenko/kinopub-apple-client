//
//  MediaItem+Fixture.swift
//  KinoPubBackend
//

import Foundation

public extension MediaItem {
  /// A made-up title for design fixtures and previews (DEBUG `-seedFixtures`): no network, a local poster.
  static func fixture(id: Int, title: String, year: Int, type: String, poster: String, imdb: Double?, views: Int,
                      plot: String = "", wide: String? = nil, cast: String = "", director: String = "",
                      kinopoisk: Double? = nil, quality: Int = 0) -> MediaItem {
    MediaItem(id: id, type: type,
              subtype: "test",
              title: title,
              year: year,
              cast: cast,
              director: director,
              genres: [
                TypeClass(id: 1, title: "Comedy", shortTitle: nil),
                TypeClass(id: 2, title: "Action", shortTitle: nil),
                TypeClass(id: 3, title: "Fantastic", shortTitle: nil),
                TypeClass(id: 4, title: "Adventure", shortTitle: nil)
              ],
              countries: [
                Country(id: 1, title: "USA"),
                Country(id: 1, title: "France"),
                Country(id: 1, title: "Canada"),
                Country(id: 1, title: "New Zeland")
              ],
              voice: "Русский. Дубляж. Red Head Sound, Русский. Дубляж. Лицензия",
              duration: Duration(average: 0, total: 230),
              langs: 0,
              quality: quality,
              plot: plot,
              imdb: 0,
              imdbRating: imdb,
              imdbVotes: 0,
              kinopoisk: 0,
              kinopoiskRating: kinopoisk,
              kinopoiskVotes: 0,
              rating: 0,
              ratingVotes: 0,
              ratingPercentage: 0,
              views: views,
              comments: 0,
              posters: Posters(small: poster, medium: poster, big: poster, wide: wide),
              trailer: nil,
              finished: true,
              advert: true,
              poorQuality: false,
              createdAt: 0,
              updatedAt: 0,
              inWatchlist: false,
              subscribed: false,
              ac3: nil,
              bookmarks: nil,
              seasons: nil,
              videos: nil,
              skeleton: false)
  }
}
