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
        if endpoint.sendsForm {
          request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
          request.httpBody = Data(Self.form(parameters).utf8)
          break
        }
        let bodyData = try? JSONSerialization.data(withJSONObject: parameters)
        request.httpBody = bodyData
      }
    }

    return request
  }

  private static func form(_ parameters: [String: Any]) -> String {
    // Stricter than a query: `&`, `=` and `+` in a folder's name must not split it.
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value }
    return parameters.sorted { $0.key < $1.key }.map { "\(encode($0.key))=\(encode("\($0.value)"))" }.joined(separator: "&")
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
