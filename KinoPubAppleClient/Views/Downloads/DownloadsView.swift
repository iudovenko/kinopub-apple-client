//
//  DownloadsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

import SwiftUI
import KinoPubBackend
import KinoPubKit

struct DownloadsView: View {
  
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @StateObject private var catalog: DownloadsCatalog
  /// Finished download waiting for the delete confirmation.
  @State private var pendingDelete: DownloadedFileInfo<DownloadMeta>?
  
  init(catalog: @autoclosure @escaping () -> DownloadsCatalog) {
    _catalog = StateObject(wrappedValue: catalog())
  }
  
  var body: some View {
    NavigationStack(path: $navigationState.downloadsRoutes) {
      ZStack {
        if catalog.isEmpty {
          emptyView
        } else {
          downloadsList
        }
      }
      .navigationTitle("Downloads")
      .background(Color.KinoPub.background)
      .navigationDestination(for: DownloadsRoutes.self) { route in
        switch route {
        case .player(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .media,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .trailerPlayer(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .trailer,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        }
      }
      .sensoryFeedback(.success, trigger: catalog.completedCount)
      .confirmationDialog("Downloads_DeleteTitle",
                          isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                          titleVisibility: .visible,
                          presenting: pendingDelete) { item in
        Button("Downloads_Delete", role: .destructive) { catalog.delete(item) }
      } message: { item in
        Text(item.metadata.localizedTitle)
      }
    }
    
  }
  
  var downloadsList: some View {
    List {
      activeDownloadsList
      downloadedFilesList
    }
    .listStyle(.inset)
    .scrollContentBackground(.hidden)
    .background(Color.KinoPub.background)
  }
  
  var activeDownloadsList: some View {
    Section {
      ForEach(catalog.activeDownloads) { download in
        // No NavigationLink: an unfinished download cannot be played, and a link swallowed taps on the row buttons.
        ActiveDownloadRow(download: download,
                          onToggle: { catalog.toggle(download: download) },
                          onCancel: { catalog.cancel(download: download) })
      }
      .onDelete(perform: { indexSet in
        catalog.deleteActiveDownload(at: indexSet)
      })
    } header: {
      if !catalog.activeDownloads.isEmpty { Text("Downloads_Active") }
    }
  }

  var downloadedFilesList: some View {
    Section {
      ForEach(catalog.downloadedItems, id: \.localFilename) { fileInfo in
        NavigationLink(value: DownloadsRoutes.player(fileInfo.metadata)) {
          DownloadedItemView(mediaItem: fileInfo.metadata, sizeOnDisk: fileInfo.sizeOnDisk)
        }
        .swipeActions(edge: .trailing) {
          Button(role: .destructive) { pendingDelete = fileInfo } label: {
            Label("Downloads_Delete", systemImage: "trash")
          }
        }
        .contextMenu {
          Button(role: .destructive) { pendingDelete = fileInfo } label: {
            Label("Downloads_Delete", systemImage: "trash")
          }
        }
      }
    } header: {
      if !catalog.downloadedItems.isEmpty { Text("Downloads_Done") }
    } footer: {
      if catalog.usedBytes > 0 {
        Text("Downloads_Used \(ByteCountFormatter.string(fromByteCount: catalog.usedBytes, countStyle: .file))")
      }
    }
  }

  var emptyView: some View {
    ContentUnavailableView {
      Label("You don't have any downloads yet", systemImage: "arrow.down.circle")
    } description: {
      Text("Downloads_EmptyHint")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.KinoPub.background)
  }
}

struct DownloadsView_Previews: PreviewProvider {
  static var previews: some View {
    
    let database = DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())
    
    let downloadManager = DownloadManager<DownloadMeta>(fileSaver: FileSaver(), database: database)
    
    DownloadsView(catalog: DownloadsCatalog(downloadsDatabase: database,
                                            downloadManager: downloadManager))
  }
}
