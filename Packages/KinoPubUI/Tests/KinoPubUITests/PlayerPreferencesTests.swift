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

  func testStudioWinsOverNumberedNames() {
    let choice = MediaSelectionChoice(language: "rus", name: "02. Многоголосый (RUS)", studio: "LostFilm", kind: "Многоголосый")
    let next = [
      MediaSelectionCandidate(language: "rus", name: "01. Дубляж (RUS)", studio: "Невафильм", kind: "Дубляж"),
      MediaSelectionCandidate(language: "rus", name: "02. Многоголосый (RUS)", studio: "Кубик в Кубе", kind: "Многоголосый"),
      MediaSelectionCandidate(language: "rus", name: "03. Многоголосый (RUS)", studio: "LostFilm", kind: "Многоголосый")
    ]
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: choice, in: next), 2)
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: choice, in: Array(next.prefix(2))), 1)
  }

  func testKindBeatsTheFirstTrackOfTheLanguage() {
    let choice = MediaSelectionChoice(language: "rus", name: "04. Многоголосый (RUS)", studio: "LostFilm", kind: "Многоголосый")
    let next = [
      MediaSelectionCandidate(language: "rus", name: "01. Дубляж (RUS)", studio: nil, kind: "Дубляж"),
      MediaSelectionCandidate(language: "rus", name: "02. Многоголосый (RUS)", studio: "NewStudio", kind: "Многоголосый")
    ]
    XCTAssertEqual(MediaSelectionMatcher.bestMatch(for: choice, in: next), 1)
  }

  func testChoiceStoredByAnOlderVersionStillReads() throws {
    let old = Data(#"{"audio":{"language":"rus","name":"Russian","isOff":false}}"#.utf8)
    XCTAssertEqual(try JSONDecoder().decode(TitleMediaSelection.self, from: old).audio,
                   MediaSelectionChoice(language: "rus", name: "Russian"))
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
