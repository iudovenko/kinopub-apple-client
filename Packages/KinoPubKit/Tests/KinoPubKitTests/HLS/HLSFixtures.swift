//
//  HLSFixtures.swift
//
//  Small playlists modelled on the real kino.pub streams (master on one host, variants / segments on a CDN).
//

import Foundation

enum HLSFixtures {
  static let masterURL = URL(string: "https://api.example.com/manifest/hls4/abc/master.m3u8?token=x")!

  static let master = """
  #EXTM3U
  #EXT-X-VERSION:4
  #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio1080",NAME="01. Многоголосый, закадровый (RUS)",LANGUAGE="rus",DEFAULT=YES,AUTOSELECT=YES,URI="https://cdn.example.net/a/1080/rus.m3u8"
  #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio1080",NAME="02. Оригинал (ENG)",LANGUAGE="eng",DEFAULT=NO,URI="https://cdn.example.net/a/1080/eng.m3u8"
  #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio720",NAME="01. Многоголосый, закадровый (RUS)",LANGUAGE="rus",DEFAULT=YES,AUTOSELECT=YES,URI="https://cdn.example.net/a/720/rus.m3u8"
  #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio720",NAME="02. Оригинал (ENG)",LANGUAGE="eng",DEFAULT=NO,URI="https://cdn.example.net/a/720/eng.m3u8"
  #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio480",NAME="01. Многоголосый, закадровый (RUS)",LANGUAGE="rus",DEFAULT=YES,URI="https://cdn.example.net/a/480/rus.m3u8"
  #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",LANGUAGE="eng",DEFAULT=NO,URI="subs/eng.m3u8"
  #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="Русские",LANGUAGE="rus",DEFAULT=NO,URI="subs/rus.m3u8"

  #EXT-X-STREAM-INF:BANDWIDTH=6000000,AVERAGE-BANDWIDTH=4000000,RESOLUTION=1920x1072,CODECS="avc1.640028,mp4a.40.2",AUDIO="audio1080",SUBTITLES="sub"
  https://cdn.example.net/v/1080/index.m3u8
  #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x714,CODECS="avc1.64001f,mp4a.40.2",AUDIO="audio720",SUBTITLES="sub"
  https://cdn.example.net/v/720/index.m3u8
  #EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=720x402,CODECS="avc1.64001e,mp4a.40.2",AUDIO="audio480",SUBTITLES="sub"
  v/480/index.m3u8
  """

  /// A plain VOD v3 playlist with `count` 10 s segments under `base`.
  static func media(count: Int, base: String = "https://cdn.example.net/v/720/", ext: String = "ts") -> String {
    var lines = ["#EXTM3U", "#EXT-X-VERSION:3", "#EXT-X-TARGETDURATION:11", "#EXT-X-MEDIA-SEQUENCE:0"]
    for index in 0..<count {
      lines.append("#EXTINF:10.010,")
      lines.append("\(base)seg-\(index).\(ext)?token=y")
    }
    lines.append("#EXT-X-ENDLIST")
    return lines.joined(separator: "\n")
  }
}
