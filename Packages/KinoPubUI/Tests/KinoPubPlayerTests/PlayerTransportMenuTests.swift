import XCTest
@testable import KinoPubPlayer

final class PlayerTransportMenuTests: XCTestCase {
  private func group(_ kind: PlayerMenuGroup.Kind, _ input: PlayerMenuInput) -> PlayerMenuGroup? {
    PlayerTransportMenu.groups(for: input).first { $0.kind == kind }
  }

  func testQualityHiddenWithoutQualitiesAndChecksTheSelected() {
    XCTAssertNil(group(.quality, PlayerMenuInput()))
    let auto = group(.quality, PlayerMenuInput(qualities: ["1080p", "720p"]))!
    XCTAssertEqual(auto.items.map(\.title), [.qualityAuto, .qualityLabel("1080p"), .qualityLabel("720p")])
    XCTAssertEqual(auto.items.filter(\.isChecked).map(\.title), [.qualityAuto])
    let picked = group(.quality, PlayerMenuInput(qualities: ["1080p", "720p"], selectedQuality: "720p"))!
    XCTAssertEqual(picked.items.filter(\.isChecked).map(\.action), [.quality("720p")])
  }

  func testAudioIsGroupedByLanguageAndHiddenForOneTrack() {
    let tracks = [PlayerAudioTrack(id: 0, title: "Дубляж", language: "Русский"),
                  PlayerAudioTrack(id: 1, title: "Оригинал", language: "Английский"),
                  PlayerAudioTrack(id: 2, title: "LostFilm", language: "Русский")]
    XCTAssertNil(group(.audio, PlayerMenuInput(audioTracks: [tracks[0]])))
    let audio = group(.audio, PlayerMenuInput(audioTracks: tracks, selectedAudio: 2))!
    XCTAssertEqual(audio.items.map(\.action), [.audio(0), .audio(2), .audio(1)])
    XCTAssertEqual(audio.items.map(\.section), [.language("Русский"), .language("Русский"), .language("Английский")])
    XCTAssertEqual(audio.items.filter(\.isChecked).map(\.title), [.audioTrack("LostFilm")])
    let single = group(.audio, PlayerMenuInput(audioTracks: [tracks[0], tracks[2]]))!
    XCTAssertEqual(single.items.map(\.section), [nil, nil])
  }

  func testSubtitlesOfOneLanguageAreNumberedAndTheReadersLanguagesComeFirst() {
    let tracks = PlayerSubtitleTrack.list([(0, "Украинский", nil), (1, "Английский", nil), (2, "Русский", nil),
                                           (4, "Русский", nil), (5, "Арабский", nil)],
                                          preferred: ["Русский", "Английский"])
    XCTAssertEqual(tracks.map(\.title), ["Русский", "Русский 2", "Английский", "Арабский", "Украинский"])
    XCTAssertEqual(tracks.map(\.id), [2, 4, 1, 5, 0])
    XCTAssertNil(group(.subtitles, PlayerMenuInput()))
    let menu = group(.subtitles, PlayerMenuInput(subtitleTracks: tracks, selectedSubtitle: 4))!
    XCTAssertEqual(menu.items.first?.action, .subtitle(nil))
    XCTAssertEqual(menu.items.filter(\.isChecked).map(\.title), [.subtitleTrack("Русский 2")])
    XCTAssertEqual(menu.items.map(\.section), [nil, nil, nil, nil, .otherLanguages, .otherLanguages])
    XCTAssertTrue(group(.subtitles, PlayerMenuInput(subtitleTracks: tracks))!.items[0].isChecked)
  }

  func testSubtitlesSayWhatSetsThemApart() {
    let tracks = PlayerSubtitleTrack.list([(0, "Русский", "для слабослышащих"), (1, "Русский", nil), (2, "Русский", nil)], preferred: [])
    XCTAssertEqual(tracks.map(\.title), ["Русский · для слабослышащих", "Русский", "Русский 2"])
    XCTAssertEqual(tracks.map(\.ordinal), [1, 2, 3])
  }

  func testSpeedOnlyWhenAskedFor() {
    XCTAssertNil(group(.speed, PlayerMenuInput(speeds: [1, 1.5])))
    let speed = group(.speed, PlayerMenuInput(speeds: [1, 1.5], speed: 1.5, includesSpeed: true))!
    XCTAssertEqual(speed.items.filter(\.isChecked).map(\.action), [.speed(1.5)])
  }

  func testSleepTimer() {
    let off = group(.sleepTimer, PlayerMenuInput(isEpisode: true))!
    XCTAssertFalse(off.isActive)
    XCTAssertEqual(off.items.map(\.title), PlayerTransportMenu.sleepMinutes.map { .sleepMinutes($0) } + [.sleepEndEpisode])
    let on = group(.sleepTimer, PlayerMenuInput(sleepTimer: .minutes(20)))!
    XCTAssertTrue(on.isActive)
    XCTAssertEqual(on.items.last?.title, .sleepOff)
    XCTAssertTrue(on.items.last!.isDestructive)
    XCTAssertTrue(on.items.contains { $0.title == .sleepEndMovie })
    XCTAssertEqual(on.items.filter(\.isChecked).map(\.action), [.sleepTimer(.minutes(20))])
  }

  func testSleepTimerCanBeLeftOutUnlessItRuns() {
    XCTAssertNil(group(.sleepTimer, PlayerMenuInput(includesSleepTimer: false)))
    XCTAssertNotNil(group(.sleepTimer, PlayerMenuInput(sleepTimer: .minutes(10), includesSleepTimer: false)))
  }

  func testEpisodesOnlyForSeries() {
    XCTAssertNil(group(.episodes, PlayerMenuInput()))
    let noNext = group(.episodes, PlayerMenuInput(isEpisode: true, hasEpisodes: true, autoplayNext: false))!
    XCTAssertEqual(noNext.items.map(\.title), [.allEpisodes, .autoplay])
    XCTAssertEqual(noNext.items.last?.action, .autoplay(true))
    XCTAssertFalse(noNext.items.last!.isChecked)
    let next = group(.episodes, PlayerMenuInput(isEpisode: true, hasEpisodes: true, hasNextEpisode: true))!
    XCTAssertEqual(next.items.map(\.title), [.allEpisodes, .nextEpisode, .autoplay])
  }

  func testEqualInputsGiveEqualMenus() {
    let input = PlayerMenuInput(qualities: ["1080p"], sleepTimer: .endOfItem, isEpisode: true, hasEpisodes: true)
    XCTAssertEqual(PlayerTransportMenu.groups(for: input), PlayerTransportMenu.groups(for: input))
  }

  func testPromptPrecedence() {
    XCTAssertNil(PlayerPrompts.current(PlayerPromptInput()))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600)), .startOver)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600, hasNextOffer: true)), .nextEpisode)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(hasNextOffer: true, playbackEnded: true, hasNextEpisode: true)),
                   .endCard(canPlayNext: true))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(playbackEnded: true, isPictureInPictureActive: true)), nil)
  }

  func testResumeOfferPromptRanksBelowTheCardsAndAboveStartOver() {
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumeOffer: 1700)), .resumeOffer(1700))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600, resumeOffer: 1700)), .resumeOffer(1700))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(hasNextOffer: true, resumeOffer: 1700)), .nextEpisode)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(playbackEnded: true, resumeOffer: 1700)),
                   .endCard(canPlayNext: false))
    XCTAssertNil(PlayerPrompts.current(PlayerPromptInput(isPictureInPictureActive: true, resumeOffer: 1700)))
  }
}
