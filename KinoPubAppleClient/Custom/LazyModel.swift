//
//  LazyModel.swift
//  KinoPubAppleClient
//

import Foundation

/// Creates an `@Observable` model on first use and keeps it. `@State(wrappedValue:)` evaluates its argument every
/// time the parent view is rebuilt, so a model whose `init` has side effects (network, subscriptions) would be
/// created and thrown away over and over; this holder is cheap to create and builds the model only once.
final class LazyModel<Model: AnyObject> {
  private var make: (() -> Model)?
  private var instance: Model?

  init(_ make: @escaping () -> Model) {
    self.make = make
  }

  var value: Model {
    if let instance { return instance }
    let created = make!()
    instance = created
    make = nil
    return created
  }
}
