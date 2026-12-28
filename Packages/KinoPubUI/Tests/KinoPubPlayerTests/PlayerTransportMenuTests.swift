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

  func testAudioNeedsTwoTracksAndComesFirst() {
    XCTAssertNil(group(.audio, PlayerMenuInput(audioTracks: [PlayerAudioTrack(id: 0, title: "Дубляж", language: "Русский")])))
    let input = PlayerMenuInput(qualities: ["1080p"], audioTracks: [PlayerAudioTrack(id: 0, title: "Невафильм · Дубляж", language: "Русский"),
                                                                    PlayerAudioTrack(id: 1, title: "LostFilm · Многоголосый", language: "Русский")],
                                selectedAudio: 1)
    XCTAssertEqual(PlayerTransportMenu.groups(for: input).first?.kind, .audio)
    let audio = group(.audio, input)!
    XCTAssertEqual(audio.title, .audio)
    XCTAssertEqual(audio.items.map(\.title), [.audioTrack("Невафильм · Дубляж"), .audioTrack("LostFilm · Многоголосый")])
    XCTAssertEqual(audio.items.filter(\.isChecked).map(\.action), [.audio(1)])
    XCTAssertEqual(audio.items.map(\.section), [nil, nil], "One language: no headings")
  }

  func testAudioLanguagesAreSectionsInTheStreamOrder() {
    let tracks = [PlayerAudioTrack(id: 0, title: "Оригинал", language: "Английский"),
                  PlayerAudioTrack(id: 1, title: "Невафильм · Дубляж", language: "Русский"),
                  PlayerAudioTrack(id: 2, title: "Director's cut", language: "Английский"),
                  PlayerAudioTrack(id: 3, title: "LostFilm · Многоголосый", language: "Русский")]
    let audio = group(.audio, PlayerMenuInput(audioTracks: tracks, selectedAudio: 3))!
    XCTAssertEqual(audio.items.map(\.action), [.audio(0), .audio(2), .audio(1), .audio(3)])
    XCTAssertEqual(audio.items.map(\.section), [.language("Английский"), .language("Английский"), .language("Русский"), .language("Русский")])
    XCTAssertEqual(audio.items.filter(\.isChecked).map(\.action), [.audio(3)])
  }

  func testSubtitlesNeedOneTrackAndOfferOffFirst() {
    XCTAssertNil(group(.subtitles, PlayerMenuInput()))
    let off = group(.subtitles, PlayerMenuInput(subtitleTracks: [PlayerSubtitleTrack(id: 2, title: "Русские")]))!
    XCTAssertEqual(off.title, .subtitles)
    XCTAssertEqual(off.items.map(\.title), [.subtitlesOff, .subtitleTrack("Русские")])
    XCTAssertEqual(off.items.map(\.action), [.subtitle(nil), .subtitle(2)])
    XCTAssertEqual(off.items.filter(\.isChecked).map(\.action), [.subtitle(nil)], "Nothing shown: off has the check")
    XCTAssertFalse(off.isActive)
  }

  func testSubtitlesCheckTheShownTrack() {
    let tracks = [PlayerSubtitleTrack(id: 0, title: "Русские"), PlayerSubtitleTrack(id: 2, title: "English")]
    let shown = group(.subtitles, PlayerMenuInput(subtitleTracks: tracks, selectedSubtitle: 2))!
    XCTAssertEqual(shown.items.filter(\.isChecked).map(\.action), [.subtitle(2)])
    XCTAssertEqual(shown.items.map(\.section), [nil, nil, nil])
  }

  func testSubtitlesFollowAudio() {
    let audio = [PlayerAudioTrack(id: 0, title: "Дубляж", language: "Русский"),
                 PlayerAudioTrack(id: 1, title: "Оригинал", language: "Английский")]
    let subtitles = [PlayerSubtitleTrack(id: 0, title: "Русские")]
    let both = PlayerTransportMenu.groups(for: PlayerMenuInput(qualities: ["1080p"], audioTracks: audio, subtitleTracks: subtitles))
    XCTAssertEqual(both.prefix(3).map(\.kind), [.audio, .subtitles, .quality])
    let one = PlayerTransportMenu.groups(for: PlayerMenuInput(qualities: ["1080p"], subtitleTracks: subtitles))
    XCTAssertEqual(one.prefix(2).map(\.kind), [.subtitles, .quality], "One dub: no «Озвучка», subtitles lead")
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
    let input = PlayerMenuInput(qualities: ["1080p"], sleepTimer: .endOfItem, isEpisode: true, hasEpisodes: true,
                                subtitleTracks: [PlayerSubtitleTrack(id: 0, title: "Русские")], selectedSubtitle: 0)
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
