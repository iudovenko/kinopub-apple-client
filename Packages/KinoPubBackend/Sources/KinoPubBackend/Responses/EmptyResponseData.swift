//
//  EmptyResponseData.swift
//
//
//  Created by Kirill Kunst on 11.11.2023.
//

import Foundation

/// Response of endpoints whose body we do not care about (e.g. marking a watch time).
/// The server may answer `{"status":200}` or a bare `null`; both count as success, so decoding is deliberately lenient.
public struct EmptyResponseData: Codable {
  public var status: Int

  private enum CodingKeys: String, CodingKey { case status }

  public init(status: Int = 200) {
    self.status = status
  }

  public init(from decoder: Decoder) throws {
    let container = try? decoder.container(keyedBy: CodingKeys.self)
    status = (try? container?.decodeIfPresent(Int.self, forKey: .status)) ?? 200
  }
}
