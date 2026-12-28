import XCTest
@testable import KinoPubUI

final class PlayerPreferencesTests: XCTestCase {

  private var defaults: UserDefaults!
  private var suiteName: String!

  override func setUp() {
    super.setUp()
    suiteName = "PlayerPreferencesTests.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    defaults = nil
    super.tearDown()
  }

  // MARK: Matcher

  private let dubs = [
    MediaSelectionCandidate(language: "ru", name: "Дубляж"),
    MediaSelectionCandidate(language: "ru", name: "LostFilm"),
    MediaSelectionCandidate(language: "en", name: "Original")
  ]

  func testMatchPrefersNameAndLanguage() {
    let choice = MediaSelectionChoice(language: "ru-RU", name: "lostfilm ")
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: choice, in: dubs), 1)
  }

  func testMatchFallsBackToNameThenLanguage() {
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "de", name: "Original"), in: dubs), 2)
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "EN", name: "Director"), in: dubs), 2)
    XCTAssertNil(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "fr", name: "Other"), in: dubs))
  }

  // MARK: Matcher by studio (1.3)

  /// Five Russian dubs, an English original; the API's studio and kind on each.
  private let voiced = [
    MediaSelectionCandidate(language: "rus", name: "01. Дубляж (RUS)", studio: "Невафильм", studioId: 1, kind: "Дубляж", kindId: 2),
    MediaSelectionCandidate(language: "rus", name: "02. Многоголосый (RUS)", studio: "Кубик в Кубе", studioId: 2, kind: "Многоголосый", kindId: 4),
    MediaSelectionCandidate(language: "rus", name: "03. Многоголосый (RUS)", studio: "LostFilm", studioId: 3, kind: "Многоголосый", kindId: 4),
    MediaSelectionCandidate(language: "rus", name: "04. Многоголосый (RUS) AC3", studio: "LostFilm", studioId: 3, kind: "Многоголосый", kindId: 4),
    MediaSelectionCandidate(language: "eng", name: "05. Оригинал (ENG)", kind: "Оригинал", kindId: 1)
  ]

  private func best(_ choice: MediaSelectionChoice, _ candidates: [MediaSelectionCandidate]? = nil) -> Int? {
    MediaSelectionMatcher.bestMatch(for: choice, in: candidates ?? voiced)
  }

  func testLevel1StudioKindAndNameTellStereoFrom51() {
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "04. Многоголосый (RUS) AC3", studio: "LostFilm", studioId: 3,
                                             kind: "Многоголосый", kindId: 4)), 3)
  }

  func testLevel2StudioAndKindWhenTheNumberMoved() {
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "07. Многоголосый (RUS)", studio: "LostFilm", studioId: 3,
                                             kind: "Многоголосый", kindId: 4)), 2)
  }

  func testLevel3StudioAloneWhenTheKindChanged() {
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "x", studio: "LostFilm", studioId: 3, kind: "Дубляж", kindId: 2)), 2)
  }

  func testLevel4UniqueNameAndLanguage() {
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "02. Многоголосый (RUS)", studio: "Другая", studioId: 99)), 1)
  }

  func testLevel5UniqueNameInAnotherLanguage() {
    XCTAssertEqual(best(MediaSelectionChoice(language: "ukr", name: "05. оригинал (eng)")), 4)
  }

  func testLevel6KindWhenTheStudioIsGone() {
    let next = voiced.filter { $0.studioId != 3 }
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "09. Многоголосый (RUS)", studio: "LostFilm", studioId: 3,
                                             kind: "Многоголосый", kindId: 4), next), 1)
  }

  func testLevel7LanguageSkipsForced() {
    let subs = [MediaSelectionCandidate(language: "rus", name: "Forced", isForced: true),
                MediaSelectionCandidate(language: "rus", name: "Full")]
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "Other"), subs), 1)
  }

  func testLevel8NothingFits() {
    XCTAssertNil(best(MediaSelectionChoice(language: "fra", name: "Autre", studio: "Gaumont", kind: "Дубляж")))
  }

  /// A stream that names its tracks by language alone: the name points to all five, so the studio and then the kind
  /// decide, not «the first Русский».
  func testNameOfManyTracksIsNoMatch() {
    let plain = voiced.map { MediaSelectionCandidate(language: $0.language, name: $0.language == "rus" ? "Русский" : "English",
                                                     studio: $0.studio, studioId: $0.studioId, kind: $0.kind, kindId: $0.kindId) }
    let gone = plain.filter { $0.studioId != 3 }
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "Русский", studio: "LostFilm", studioId: 3,
                                             kind: "Многоголосый", kindId: 4), gone), 1)
  }

  func testIdsWinOverRenamedTitles() {
    // The studio was renamed in the API: same id, new title.
    var renamed = voiced
    renamed[2].studio = "LostFilm (TV)"
    renamed[3].studio = "LostFilm (TV)"
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "x", studio: "LostFilm", studioId: 3), renamed), 2)
    // Another studio took the old title: the id says it is not ours.
    renamed[0].studio = "LostFilm"
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "x", studio: "LostFilm", studioId: 3), renamed), 2)
    // No id on the choice (an older record): the title decides.
    XCTAssertEqual(best(MediaSelectionChoice(language: "rus", name: "x", studio: "lostfilm"), renamed), 0)
  }

  func testStudioNeedsTheLanguage() {
    let choice = MediaSelectionChoice(language: "eng", name: "x", studio: "LostFilm", studioId: 3)
    XCTAssertEqual(best(choice), 4, "LostFilm is Russian here: the English track by language")
  }

  /// What 1.2 stored: the system's name «Русский» only. Several tracks or none carry it, so the first Russian one
  /// plays, as before.
  func testChoiceStoredBy12PicksTheFirstTrackOfTheLanguage() throws {
    let old = Data(#"{"audio":{"language":"rus","name":"Русский","isOff":false},"subtitle":{"isOff":true}}"#.utf8)
    let selection = try JSONDecoder().decode(TitleMediaSelection.self, from: old)
    XCTAssertEqual(selection.audio, MediaSelectionChoice(language: "rus", name: "Русский"))
    XCTAssertEqual(selection.subtitle, .off)
    XCTAssertNil(selection.audio?.studioId)
    XCTAssertEqual(best(selection.audio!), 0)
    let plain = voiced.map { MediaSelectionCandidate(language: $0.language, name: "Русский", studio: $0.studio, studioId: $0.studioId) }
    XCTAssertEqual(best(selection.audio!, plain), 0)
  }

  /// Reading does not rewrite the record; only a pick does, in the new format.
  func testReadingDoesNotRewriteAnOldRecord() {
    let old = Data(#"{"audio":{"language":"rus","name":"Русский","isOff":false}}"#.utf8)
    defaults.set(old, forKey: MediaSelectionMemory.keyPrefix + "7")
    let memory = MediaSelectionMemory(defaults: defaults)
    _ = memory.selection(forTitle: 7)
    XCTAssertEqual(defaults.data(forKey: MediaSelectionMemory.keyPrefix + "7"), old)
    memory.remember(audio: MediaSelectionChoice(language: "rus", name: "03. Многоголосый (RUS)", studio: "LostFilm", studioId: 3), forTitle: 7)
    XCTAssertEqual(memory.selection(forTitle: 7).audio?.studioId, 3)
  }

  // MARK: Write policy

  func testFallbackAndAutomaticChangesAreNotRemembered() {
    let rich = MediaSelectionChoice(language: "rus", name: "x", studio: "LostFilm", studioId: 3)
    XCTAssertFalse(MediaSelectionWritePolicy.shouldRemember(selected: 1, applied: 1, hasDescriptor: true, stored: rich),
                   "The fallback the player put on is not a pick")
    XCTAssertTrue(MediaSelectionWritePolicy.shouldRemember(selected: 2, applied: 1, hasDescriptor: true, stored: rich))
    XCTAssertFalse(MediaSelectionWritePolicy.shouldRemember(selected: 2, applied: 1, hasDescriptor: false, stored: rich),
                   "A track without the API's data must not erase the studio")
    XCTAssertTrue(MediaSelectionWritePolicy.shouldRemember(selected: 2, applied: 1, hasDescriptor: false,
                                                           stored: MediaSelectionChoice(language: "rus", name: "Русский")))
    XCTAssertTrue(MediaSelectionWritePolicy.shouldRemember(selected: 2, applied: 1, hasDescriptor: false, stored: nil))
    XCTAssertTrue(MediaSelectionWritePolicy.shouldRemember(selected: nil, applied: 1, hasDescriptor: true, stored: nil),
                  "Subtitles turned off")
  }

  func testOffAndEmptyNeverMatch() {
    XCTAssertNil(MediaSelectionMatcher.bestMatch(for: .off, in: dubs))
    XCTAssertNil(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "ru", name: "Дубляж"), in: []))
  }

  func testForcedSubtitlesOnlyByExactName() {
    let subs = [
      MediaSelectionCandidate(language: "ru", name: "Forced", isForced: true),
      MediaSelectionCandidate(language: "ru", name: "Full")
    ]
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "ru", name: nil), in: subs), 1)
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: MediaSelectionChoice(language: "ru", name: "Forced"), in: subs), 0)
  }

  // MARK: Memory

  func testMemoryIsPerTitleAndKeepsBothKinds() {
    let memory = MediaSelectionMemory(defaults: defaults)
    XCTAssertEqual(memory.selection(forTitle: 1), TitleMediaSelection())
    memory.remember(audio: MediaSelectionChoice(language: "ru", name: "LostFilm"), forTitle: 1)
    memory.remember(subtitle: .off, forTitle: 1)
    memory.remember(audio: MediaSelectionChoice(language: "en", name: "Original"), forTitle: 2)

    let first = memory.selection(forTitle: 1)
    XCTAssertEqual(first.audio?.name, "LostFilm")
    XCTAssertEqual(first.subtitle, .off)
    XCTAssertEqual(memory.selection(forTitle: 2).audio?.language, "en")
    XCTAssertNil(memory.selection(forTitle: 2).subtitle)
  }

  // MARK: Speed

  func testSpeedRoundTripAndValidation() {
    XCTAssertEqual(PlaybackSpeedPreference.load(from: defaults), 1)
    XCTAssertTrue(PlaybackSpeedPreference.save(1.5, to: defaults))
    XCTAssertEqual(PlaybackSpeedPreference.load(from: defaults), 1.5)
    XCTAssertFalse(PlaybackSpeedPreference.save(0, to: defaults))
    XCTAssertFalse(PlaybackSpeedPreference.save(3, to: defaults))
    XCTAssertEqual(PlaybackSpeedPreference.load(from: defaults), 1.5)
    defaults.set(Float(7), forKey: PlaybackSpeedPreference.defaultsKey)
    XCTAssertEqual(PlaybackSpeedPreference.load(from: defaults), 1)
  }

  // MARK: Resume

  func testResumePolicy() {
    XCTAssertNil(ResumePolicy.resumeTime(saved: nil, duration: 3000))
    XCTAssertNil(ResumePolicy.resumeTime(saved: 5, duration: 3000))
    XCTAssertEqual(ResumePolicy.resumeTime(saved: 197, duration: 3000), 197)
    XCTAssertEqual(ResumePolicy.resumeTime(saved: 197, duration: nil), 197)
    XCTAssertEqual(ResumePolicy.resumeTime(saved: 197, duration: .nan), 197)
    XCTAssertNil(ResumePolicy.resumeTime(saved: 2980, duration: 3000))
    XCTAssertNil(ResumePolicy.resumeTime(saved: 2900, duration: 3000))
  }

  // MARK: Closing the player

  func testCloseCountsAsFinished() {
    XCTAssertTrue(PlayerClosePolicy.isFinished(position: 100, duration: 3000, countdownVisible: true))
    XCTAssertTrue(PlayerClosePolicy.isFinished(position: 2850, duration: 3000, countdownVisible: false))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2849, duration: 3000, countdownVisible: false))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2900, duration: nil, countdownVisible: false))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: .nan, duration: 3000, countdownVisible: false))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 10, duration: 0, countdownVisible: false))
  }

  func testMovieCreditsCountAsFinished() {
    XCTAssertTrue(PlayerClosePolicy.isFinished(position: 2700, duration: 3000, countdownVisible: false, isMovie: true))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2699, duration: 3000, countdownVisible: false, isMovie: true))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2700, duration: 3000, countdownVisible: false))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2900, duration: nil, countdownVisible: false, isMovie: true))
    XCTAssertFalse(PlayerClosePolicy.isFinished(position: 2900, duration: .nan, countdownVisible: false, isMovie: true))
  }

  func testMovieInTheCreditsStartsOver() {
    XCTAssertNil(ResumePolicy.resumeTime(saved: 2760, duration: 3000, isMovie: true))
    XCTAssertEqual(ResumePolicy.resumeTime(saved: 2760, duration: 3000), 2760)
    XCTAssertEqual(ResumePolicy.resumeTime(saved: 2690, duration: 3000, isMovie: true), 2690)
    XCTAssertNil(ResumeOfferPolicy.offer(saved: 2760, duration: 3000, position: 0, isMovie: true))
    XCTAssertEqual(ResumeOfferPolicy.offer(saved: 2760, duration: 3000, position: 0), 2760)
  }

  func testCloseSavesPosition() {
    XCTAssertFalse(PlayerClosePolicy.shouldSavePosition(30, startedOver: false))
    XCTAssertTrue(PlayerClosePolicy.shouldSavePosition(61, startedOver: false))
    XCTAssertTrue(PlayerClosePolicy.shouldSavePosition(0, startedOver: true))
    XCTAssertTrue(PlayerClosePolicy.shouldSavePosition(30, startedOver: true))
    XCTAssertFalse(PlayerClosePolicy.shouldSavePosition(.nan, startedOver: true))
  }

  // MARK: Next episode countdown

  func testCountdownWindow() {
    let countdown = NextEpisodeCountdown()
    XCTAssertNil(countdown.remaining(currentTime: 100, duration: 2400))
    XCTAssertNil(countdown.remaining(currentTime: 2374, duration: 2400))
    XCTAssertEqual(countdown.remaining(currentTime: 2375, duration: 2400), 25)
    XCTAssertEqual(countdown.remaining(currentTime: 2390, duration: 2400), 10)
    XCTAssertEqual(countdown.remaining(currentTime: 2405, duration: 2400), 0)
    XCTAssertNil(countdown.remaining(currentTime: 50, duration: 60), "short clips never show the card")
    XCTAssertNil(countdown.remaining(currentTime: .nan, duration: 2400))
  }

  func testCountdownProgressAndRearm() {
    let countdown = NextEpisodeCountdown(leadTime: 20)
    XCTAssertEqual(countdown.progress(remaining: 20), 1)
    XCTAssertEqual(countdown.progress(remaining: 5), 0.25)
    XCTAssertEqual(countdown.progress(remaining: -1), 0)
    XCTAssertFalse(countdown.shouldRearm(currentTime: 2390, duration: 2400))
    XCTAssertFalse(countdown.shouldRearm(currentTime: 2376, duration: 2400))
    XCTAssertTrue(countdown.shouldRearm(currentTime: 2300, duration: 2400))
  }

  func testSkipMidEpisodeKeepsItUnwatched() {
    XCTAssertFalse(EpisodeSkipPolicy.marksFinished(position: 1200, duration: 2400, countdownVisible: false, ended: false))
    XCTAssertFalse(EpisodeSkipPolicy.marksFinished(position: 0, duration: nil, countdownVisible: false, ended: false))
  }

  func testSkipNearTheEndCountdownOrEndedMarksWatched() {
    XCTAssertTrue(EpisodeSkipPolicy.marksFinished(position: 2300, duration: 2400, countdownVisible: false, ended: false))
    XCTAssertTrue(EpisodeSkipPolicy.marksFinished(position: 100, duration: 2400, countdownVisible: true, ended: false))
    XCTAssertTrue(EpisodeSkipPolicy.marksFinished(position: .nan, duration: nil, countdownVisible: false, ended: true))
  }
}
