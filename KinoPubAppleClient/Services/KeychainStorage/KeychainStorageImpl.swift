//
//  KeychainStorageImpl.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import OSLog
import Security
import KinoPubLogging

/// Generic-password items in the keychain (service + account), the same layout the former KeychainAccess wrapper used,
/// so a stored session survives the switch.
final class KeychainStorageImpl: KeychainStorage {

  private let service = "com.kunst.kinopub"

  private func query(for key: String? = nil) -> [String: Any] {
    var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
    if let key { query[kSecAttrAccount as String] = key }
    return query
  }

  public func object<Value>(for key: Key<Value>) -> Value? where Value: Decodable, Value: Encodable {
    var query = query(for: key.rawValue)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    guard status != errSecItemNotFound else { return nil }
    guard status == errSecSuccess, let data = result as? Data else {
      Logger.app.error("[KEYCHAIN] read failed: \(status)")
      return nil
    }
    do {
      return try JSONDecoder().decode(Value.self, from: data)
    } catch {
      Logger.app.error("[KEYCHAIN] \(error)")
      return nil
    }
  }

  public func setObject<Value>(_ object: Value?, for key: Key<Value>) where Value: Decodable, Value: Encodable {
    do {
      let data = try JSONEncoder().encode(object)
      let attributes: [String: Any] = [kSecValueData as String: data,
                                       kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
      var status = SecItemUpdate(query(for: key.rawValue) as CFDictionary, attributes as CFDictionary)
      if status == errSecItemNotFound {
        status = SecItemAdd(query(for: key.rawValue).merging(attributes) { $1 } as CFDictionary, nil)
      }
      if status != errSecSuccess { Logger.app.error("[KEYCHAIN] write failed: \(status)") }
    } catch {
      Logger.app.error("[KEYCHAIN] \(error)")
    }
  }

  func clear() {
    let status = SecItemDelete(query() as CFDictionary)
    if status != errSecSuccess && status != errSecItemNotFound { Logger.app.error("[KEYCHAIN] clear failed: \(status)") }
  }
}
