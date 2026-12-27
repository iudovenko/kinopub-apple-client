import XCTest
@testable import KinoPubKit

final class SubtitleSurveyTests: XCTestCase {
  func testCountsCuesAndSounds() {
    let survey = SubtitleSurvey(webVTT: [
      "WEBVTT\r\n\r\n1\r\n00:01.000 --> 00:02.000\r\nПривет\r\n\r\n00:03.000 --> 00:04.000\r\n[музыка]\r\n",
      "WEBVTT\n\n00:05.000 --> 00:06.000\n♪ Ла-ла ♪\n\nNOTE x\n"
    ])
    XCTAssertEqual(survey, SubtitleSurvey(cues: 3, soundCues: 2))
  }

  func testAuthorComesFromTheCredit() {
    func author(_ line: String) -> String? { SubtitleSurvey(webVTT: ["WEBVTT\n\n00:01.000 --> 00:02.000\n\(line)\n"]).author }
    XCTAssertEqual(author("Перевод субтитров: Иван Иванов."), "Иван Иванов")
    XCTAssertEqual(author("<i>Subtitles by Jane Doe</i>"), "Jane Doe")
    XCTAssertNil(author("Субтитры мне не нужны"))
    XCTAssertNil(author("Я главный редактор"))
  }

  func testTraits() {
    let full = SubtitleSurvey(cues: 400, soundCues: 1)
    let captions = SubtitleSurvey(cues: 500, soundCues: 90)
    let signs = SubtitleSurvey(cues: 15, soundCues: 3)
    let all = [full, captions, signs]
    XCTAssertNil(full.trait(among: all))
    XCTAssertEqual(captions.trait(among: all), .captions)
    XCTAssertEqual(signs.trait(among: all), .partial)
  }
}
