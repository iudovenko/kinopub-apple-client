//
//  FilterModel.swift
//  KinoPubAppleClient
//
//  Created by Claude on 13.12.2026.
//

import Foundation
import KinoPubBackend

/// The Main tab filter sheet and the Search tab filter bar share one model, `CatalogFilter` (KinoPubBackend),
/// which also documents which criteria are applied by the server and which on the client.
/// Main only uses the year, genre and rating criteria, all applied client-side to the loaded catalog.
typealias MediaFilter = CatalogFilter
