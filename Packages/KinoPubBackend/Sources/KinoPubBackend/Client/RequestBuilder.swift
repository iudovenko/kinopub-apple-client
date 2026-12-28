//
//  RequestBuilder.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

internal class RequestBuilder {
  let baseURL: URL

  init(baseURL: URL) {
    self.baseURL = baseURL
  }

  func build(with endpoint: Endpoint) -> URLRequest? {
    guard let url = URL(string: endpoint.path, relativeTo: baseURL) else { return nil }

    var request = URLRequest(url: url)
    request.httpMethod = endpoint.method

    if let headers = endpoint.headers {
      for (key, value) in headers {
        request.addValue(value, forHTTPHeaderField: key)
      }
    }

    if let parameters = endpoint.parameters {
      switch endpoint.method {
      case "GET":
        request = convertParamsToURL(for: url, request: request, endpoint: endpoint)
      default:
        if endpoint.forceSendAsGetParams {
          request = convertParamsToURL(for: url, request: request, endpoint: endpoint)
          break
        }
        if endpoint.sendsFormBody {
          request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
          request.httpBody = Self.formBody(parameters)
          break
        }
        let bodyData = try? JSONSerialization.data(withJSONObject: parameters)
        request.httpBody = bodyData
      }
    }

    return request
  }

  /// `key=value&…`, sorted, values percent-encoded like a form (no `&`, `=`, `+` left raw).
  static func formBody(_ parameters: [String: Any]) -> Data? {
    var allowed = CharacterSet.urlQueryAllowed
    allowed.remove(charactersIn: "&=+")
    return parameters.sorted { $0.key < $1.key }
      .map { key, value in
        let encode = { (text: String) in text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text }
        return "\(encode(key))=\(encode("\(value)"))"
      }
      .joined(separator: "&")
      .data(using: .utf8)
  }

  private func convertParamsToURL(for url: URL, request: URLRequest, endpoint: Endpoint) -> URLRequest {
    var request = request
    var components = URLComponents(url: url, resolvingAgainstBaseURL: true)!
    if let parameters = endpoint.parameters {
      components.queryItems = parameters.sorted(by: { $0.key < $1.key }).map { (key, value) in
        return URLQueryItem(name: key, value: "\(value)")
      }
    }
    request.url = components.url
    return request
  }
}
