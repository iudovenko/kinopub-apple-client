//
//  PlatformAdapters.swift
//  KinoPubUI
//
//  One screen, the difference lives here (docs/specs/mac-architecture.md §3): screens call these instead of
//  `#if os` in their bodies.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
public typealias PlatformFont = UIFont
public typealias PlatformColor = UIColor
#else
import AppKit
public typealias PlatformFont = NSFont
public typealias PlatformColor = NSColor
#endif

public extension ToolbarItemPlacement {
  /// The navigation bar's trailing edge on iOS, the window toolbar's main slot on a Mac.
  static var primaryTrailing: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#else
    .primaryAction
#endif
  }

  /// The navigation bar's leading edge on iOS, the toolbar's navigation slot on a Mac.
  static var secondaryLeading: ToolbarItemPlacement {
#if os(iOS)
    .topBarLeading
#else
    .navigation
#endif
  }
}

public extension View {
  /// A small title in the navigation bar on iOS; a Mac always shows the title in the window toolbar. A TV shows no bar
  /// title: tvOS draws it grey and centred over the page, so a TV page names itself in its own big header (`WallPage`).
  func inlineNavigationTitle() -> some View {
#if os(iOS)
    navigationBarTitleDisplayMode(.inline)
#elseif os(tvOS)
    toolbar(.hidden, for: .navigationBar)
#else
    self
#endif
  }

  /// A large title that turns inline on scroll (iOS); nothing on a Mac.
  func largeNavigationTitle() -> some View {
#if os(iOS)
    navigationBarTitleDisplayMode(.large)
#else
    self
#endif
  }

  /// Hides the navigation bar on iOS. A Mac keeps its window toolbar: back and search live there.
  func hidesNavigationBar(_ hidden: Bool) -> some View {
#if os(iOS) || os(tvOS)
    toolbar(hidden ? .hidden : .automatic, for: .navigationBar)
#else
    self
#endif
  }

  /// The navigation bar's background visibility on iOS (with `fill` as the backing when visible); nothing on a Mac.
  @ViewBuilder
  func navigationBarBackground(_ visibility: Visibility, fill: Color? = nil) -> some View {
#if os(iOS)
    if let fill {
      toolbarBackgroundVisibility(visibility, for: .navigationBar)
        .toolbarBackground(fill, for: .navigationBar)
    } else {
      toolbarBackgroundVisibility(visibility, for: .navigationBar)
    }
#else
    self
#endif
  }
}

public extension View {
  /// A list in selection mode (`editMode` on iOS); a Mac list selects without one.
  func listEditing(_ isEditing: Bool) -> some View {
#if os(iOS)
    environment(\.editMode, .constant(isEditing ? .active : .inactive))
#else
    self
#endif
  }

  /// A menu stays open after a pick on iOS (toggling several folders); a Mac closes it, as its menus do.
  func keepsMenuOpenOnAction() -> some View {
#if os(iOS)
    menuActionDismissBehavior(.disabled)
#else
    self
#endif
  }

  /// The gap between list rows on iOS; a Mac keeps its own.
  func rowSpacing(_ spacing: CGFloat) -> some View {
#if os(iOS)
    listRowSpacing(spacing)
#else
    self
#endif
  }

  /// Put after a `.confirmationDialog` / `.alert` whose screen keeps the app's white tint below it
  /// (`.tint(Color.KinoPub.text)` before the dialog). A TV draws the focused dialog button white and its label in the
  /// tint, so the white tint left a blank pill («Отмена»); the system tint gives it dark text. Touch screens and the Mac
  /// keep the white tint.
  func systemDialogTint() -> some View {
#if os(tvOS)
    tint(nil)
#else
    self
#endif
  }
}

public extension View {
  /// A capsule chip button (kind segments, «Фильтры», filter and recent-query chips, «Смотреть»). A TV's focused chip
  /// is white with dark text, a little bigger, with a shadow (docs/specs/tvos-1.3.md §11): the label's `primary` /
  /// `KinoPub.text` turn dark by themselves. Touch screens keep the plain style.
  @ViewBuilder
  func chipButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVChipButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// Inside a chip's label: its fill and ink by whether it is the picked one. Touch screens: the picked chip white with
  /// black text, the others clear. A TV keeps white for the focus (`chipButtonStyle`): the picked chip is a light
  /// translucent capsule (white 0.24) with white text, the others clear, so focus and pick never look alike.
  @ViewBuilder
  func chipSelection(_ isSelected: Bool) -> some View {
#if os(tvOS)
    foregroundStyle(Color.KinoPub.text)
      .background { Capsule().fill(Color.white.opacity(isSelected ? 0.24 : 0)) }
#else
    foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
      .background { if isSelected { Capsule().fill(Color.white) } }
#endif
  }

  /// Inside a glass chip's label («Фильтры», «Что посмотреть?», season and cast chips): the glass capsule on touch
  /// screens (`tinted`: white glass with black text). A TV draws no glass (white glass under a white focus was the
  /// same white, focus did not show): a quiet translucent capsule (brighter when `tinted`), white in focus.
  /// `faint`: on touch screens a lightly tinted, still glass with white text (the lists' «Фильтры»).
  @ViewBuilder
  func chipGlass(tinted: Bool = false, faint: Bool = false) -> some View {
#if os(tvOS)
    foregroundStyle(Color.KinoPub.text)
      .background { Capsule().fill(Color.white.opacity(tinted ? 0.24 : 0.1)) }
#else
    if faint {
      foregroundStyle(Color.KinoPub.text)
        .glassEffect(tinted ? .regular.tint(.white.opacity(0.25)) : .regular, in: Capsule())
    } else {
      foregroundStyle(tinted ? Color.black : Color.KinoPub.text)
        .glassEffect(tinted ? .regular.tint(.white).interactive() : .regular.interactive(), in: Capsule())
    }
#endif
  }

  /// «Все ›» of a shelf. In a TV's focus a white capsule with dark text around the label, which does not move;
  /// elsewhere `.plain`.
  @ViewBuilder
  func seeAllButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVSeeAllButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// The remote's Play/Pause button on this view (a TV); nil leaves it alone. Nothing elsewhere.
  @ViewBuilder
  func onPlayButton(_ action: (() -> Void)?) -> some View {
#if os(tvOS)
    if let action { onPlayPauseCommand(perform: action) } else { self }
#else
    self
#endif
  }

  /// The remote's Back button inside this view; nil leaves it to the system. Nothing elsewhere.
  @ViewBuilder
  func onBack(_ action: (() -> Void)?) -> some View {
#if os(tvOS)
    if let action { onExitCommand(perform: action) } else { self }
#else
    self
#endif
  }

  /// Inside a button's label: runs `action` when that button gets the focus (a TV; touch screens have none).
  func onButtonFocus(perform action: @escaping () -> Void) -> some View {
    modifier(ButtonFocusObserver(action: action))
  }

  /// Inside a button's label: runs `action` with `true` when that button gets the focus and `false` when it loses it.
  func onButtonFocusChange(perform action: @escaping (Bool) -> Void) -> some View {
    modifier(ButtonFocusChangeObserver(action: action))
  }

  /// Inside the label of a switch's option (kinds, folders, seasons, a list's order): picks it once the focus has
  /// rested on it for `ChromeMetrics.segmentFocusSettle`, as a TV's top tabs, so switching takes no press and sweeping
  /// across loads nothing on the way. A press still picks at once. Not while `isEnabled` is false (a switch that would
  /// throw away what the page holds, such as filters). Nothing where the settle is nil (touch screens, the Mac).
  func selectsOnFocus(isSelected: Bool, isEnabled: Bool = true, perform action: @escaping () -> Void) -> some View {
    modifier(SelectsOnFocus(isSelected: isSelected, isEnabled: isEnabled, action: action))
  }

  /// A card that opens something (a poster). A TV puts no platter around it: what is marked with `artworkLift` rises,
  /// tilts and shines under the focus, as an icon of the Home Screen, and the caption stays below. Not the system
  /// `.borderless`: it lifts the picture inside the card as well, which then stretches in its frame. Only for labels
  /// that carry an `artworkLift`, or the focus would not show. Elsewhere `.plain`.
  @ViewBuilder
  func cardButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVCardButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// The part of a card that rises in a TV's focus (see `cardButtonStyle`), whole: frame, marks and all. A page opened
  /// from the card grows out of this part (`artworkZoomSource`, `zoomsOpen`). Nothing elsewhere.
  @ViewBuilder
  func artworkLift(cornerRadius: CGFloat) -> some View {
#if os(tvOS)
    modifier(TVArtworkLift(cornerRadius: cornerRadius))
#else
    self
#endif
  }

  /// Opens out of the card marked with `artworkZoomSource` (a TV); elsewhere pages are pushed as usual.
  @ViewBuilder
  func zoomsOpen(from source: some Hashable, in namespace: Namespace.ID) -> some View {
#if os(tvOS)
    navigationTransition(.zoom(sourceID: source, in: namespace))
#else
    self
#endif
  }

  /// A button that is a whole settings row (logout, hidden titles). A TV draws a platter per row, as its system
  /// Settings do: white with black text in focus; touch screens keep the plain row.
  @ViewBuilder
  func settingsRowButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVSettingsRowButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// A settings row that only shows a value. A TV draws it as the other rows' platter and lets it take the focus (its
  /// column scrolls by focus, as the system Settings' info rows do); touch screens keep the plain row, read as one.
  @ViewBuilder
  func settingsInfoRow() -> some View {
#if os(tvOS)
    Button {} label: { self }.buttonStyle(TVSettingsRowButtonStyle())
#else
    accessibilityElement(children: .combine)
#endif
  }

  /// A switch in a settings row. A TV shows it as a row with On / Off at the end (the texts come from the app:
  /// this package has no strings); elsewhere the system switch.
  @ViewBuilder
  func settingsToggleStyle(on: Text, off: Text) -> some View {
#if os(tvOS)
    toggleStyle(TVSettingsToggleStyle(on: on, off: off))
#else
    self
#endif
  }

  /// A sheet on touch screens; the whole screen on a TV, whose sheet is a narrow card (the filters' form was squeezed
  /// into it, «Готово» running into the title).
  func pageSheet<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
#if os(tvOS)
    fullScreenCover(isPresented: isPresented, content: content)
#else
    sheet(isPresented: isPresented, content: content)
#endif
  }

  /// A menu picker in a form row. A TV draws such a picker as its value alone, so the row puts the title beside it;
  /// elsewhere the picker shows its own title.
  @ViewBuilder
  func titledMenuRow(_ title: LocalizedStringKey) -> some View {
#if os(tvOS)
    LabeledContent { labelsHidden() } label: { Text(title) }
#else
    self
#endif
  }

  /// The sign-in screen's outlined button. A TV uses the system button (its focus platter); a Mac a plain button
  /// in the same outline as iOS.
  @ViewBuilder
  func outlinedActionButton() -> some View {
#if os(tvOS)
    self
#else
    outlinedAction()
#endif
  }

#if !os(tvOS)
  private func outlinedAction() -> some View {
#if os(macOS)
    buttonStyle(PlainButtonStyle())
      .foregroundStyle(Color.KinoPub.text)
      .padding(.all, 20.0)
      .overlay { RoundedRectangle(cornerRadius: 10).stroke(Color.KinoPub.text, lineWidth: 2) }
#else
    foregroundColor(Color.KinoPub.text)
      .padding(.all, 20.0)
      .overlay { RoundedRectangle(cornerRadius: 10).stroke(Color.KinoPub.text, lineWidth: 2) }
#endif
  }
#endif

  /// A screen that must not be left with Back (the sign-in sheet: closing it would leave an empty signed-out app).
  /// A TV's Menu button closes sheets on its own; elsewhere `interactiveDismissDisabled` already holds it.
  @ViewBuilder
  func keepsOnBack() -> some View {
#if os(tvOS)
    onExitCommand {}
#else
    self
#endif
  }

  /// The «on» colour of a switch. Not on a TV: there a Toggle is a button showing «Вкл.» / «Выкл.», and the tint
  /// fills the whole button whatever its state, so «off» read as «on».
  @ViewBuilder
  func switchTint(_ color: Color) -> some View {
#if os(tvOS)
    self
#else
    tint(color)
#endif
  }

  /// A search field over a short pick list. Not on a TV: there it takes Back for itself (the list could not be left
  /// with the remote), and a few dozen rows are quicker to scroll than to type.
  @ViewBuilder
  func listSearchable(text: Binding<String>, prompt: Text) -> some View {
#if os(tvOS)
    self
#else
    searchable(text: text, prompt: prompt)
#endif
  }

  /// One focus area for the remote (Up from anywhere below lands in it, not past it); nothing on touch screens.
  @ViewBuilder
  func focusGroup() -> some View {
#if os(tvOS)
    focusSection()
#else
    self
#endif
  }

  /// A loading placeholder in a grid of links. A TV's focus would land on it (and open a mock title), so there it
  /// is disabled; touch screens already block taps on the loading grid.
  @ViewBuilder
  func inertPlaceholder(_ isPlaceholder: Bool) -> some View {
#if os(tvOS)
    disabled(isPlaceholder)
#else
    self
#endif
  }

  /// The big title that sits on the row of the toolbar buttons (`.inlineLarge`); a Mac keeps its toolbar. A TV shows
  /// no bar title (see `inlineNavigationTitle`).
  func inlineLargeTitle() -> some View {
#if os(iOS)
    toolbarTitleDisplayMode(.inlineLarge)
#elseif os(tvOS)
    toolbar(.hidden, for: .navigationBar)
#else
    self
#endif
  }

  /// `.inlineLarge` on a phone, `.inline` elsewhere; no bar title on a TV.
  func inlineLargeTitle(when compact: Bool) -> some View {
#if os(iOS)
    toolbarTitleDisplayMode(compact ? .inlineLarge : .inline)
#elseif os(tvOS)
    toolbar(.hidden, for: .navigationBar)
#else
    self
#endif
  }

  /// iPad: the tab bar turns into a sidebar on request. A TV keeps its system tab bar at the top.
  func sidebarAdaptableTabs() -> some View {
#if os(iOS) || os(macOS)
    tabViewStyle(.sidebarAdaptable)
#else
    self
#endif
  }

  /// The phone's tab bar shrinks while scrolling down; nothing to shrink elsewhere.
  func minimizesTabBarOnScroll() -> some View {
#if os(iOS)
    tabBarMinimizeBehavior(.onScrollDown)
#else
    self
#endif
  }

  /// A drag of 80 pt towards `edge` (down or trailing) runs `action`: a panel pushed away. A TV has no touch; its
  /// panels close with the remote's Back button.
  func swipeToClose(_ edge: Edge, perform action: @escaping () -> Void) -> some View {
#if os(tvOS)
    self
#else
    gesture(DragGesture(minimumDistance: 30).onEnded { value in
      let distance = edge == .bottom || edge == .top ? value.translation.height : value.translation.width
      if distance > 80 { action() }
    })
#endif
  }

  /// The system bar material under a bottom button row; a TV has no bars, a thick material stands in.
  func barBackground() -> some View {
#if os(tvOS)
    background(.thickMaterial)
#else
    background(.bar)
#endif
  }

  /// The system search field. A TV's field is its own screen, so it cannot be raised from code.
  /// On an iPhone the search tab's field lives in the tab bar and shows without being raised. Where the tab bar is a
  /// side rail (a foldable on its side: tall window, system bars on a side) it has no room for the field, so there the
  /// field is pinned under the title instead (`SearchFieldPlacement`).
  func searchField(text: Binding<String>, isPresented: Binding<Bool>, prompt: Text) -> some View {
#if os(tvOS)
    searchable(text: text, prompt: prompt)
#elseif os(iOS)
    modifier(SearchFieldPlacement(text: text, isPresented: isPresented, prompt: prompt))
#else
    searchable(text: text, isPresented: isPresented, prompt: prompt)
#endif
  }

  /// A corner «···» that repeats the card's long-press menu. On a TV it would be a second focus stop on every card;
  /// the remote's long press opens the same menu (docs/specs/tvos.md §1.2), so the button goes.
  @ViewBuilder
  func duplicatesLongPressMenu() -> some View {
#if os(tvOS)
    EmptyView()
#else
    self
#endif
  }

  /// Hides a list's or form's own background (not available on a TV, whose lists have none).
  func hidesScrollBackground() -> some View {
#if os(tvOS)
    self
#else
    scrollContentBackground(.hidden)
#endif
  }
}

public extension Color {
  /// A platform color (`UIColor` / `NSColor`) as a SwiftUI color.
  init(platform color: PlatformColor) {
#if canImport(UIKit)
    self.init(uiColor: color)
#else
    self.init(nsColor: color)
#endif
  }
}

/// The system share button; nothing on a TV, which has nowhere to share to (docs/specs/tvos.md §3).
public struct PlatformShareLink<Label: View>: View {
  let url: URL
  let label: Label

  public init(item url: URL, @ViewBuilder label: () -> Label) {
    self.url = url
    self.label = label()
  }

  public var body: some View {
#if os(tvOS)
    EmptyView()
#else
    ShareLink(item: url) { label }
#endif
  }
}

#if os(tvOS)
/// The capsule goes around the label without moving it: unfocused, the text ends at the screen's margin. The label is
/// drawn as on a light screen in focus, so its `primary` turns dark.
private struct TVSeeAllButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Link(configuration: configuration)
  }

  private struct Link: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.colorScheme) private var colorScheme
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .environment(\.colorScheme, isFocused ? .light : colorScheme)
        .background {
          // The label has 12 pt of its own on the left.
          Capsule().fill(Color.white.opacity(isFocused ? 1 : 0))
            .padding(EdgeInsets(top: -8, leading: -12, bottom: -8, trailing: -24))
        }
        .scaleEffect(configuration.isPressed || reduceMotion ? 1 : (isFocused ? 1.05 : 1))
        .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 12, y: 6)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}

/// No platter: the card's `artworkLift` shows the focus; a press sinks the card a little (not with Reduce Motion).
#if os(tvOS)
private struct TVArtworkLift: ViewModifier {
  let cornerRadius: CGFloat
  @Environment(\.artworkZoomSource) private var zoom

  func body(content: Content) -> some View {
    source(content)
      .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .hoverEffect(.highlight)
  }

  /// Under the lift: a transition source cuts what it holds to its bounds, and a card that grows inside one does not
  /// look grown.
  @ViewBuilder
  private func source(_ content: Content) -> some View {
    if let zoom { content.matchedTransitionSource(id: zoom.id, in: zoom.namespace) } else { content }
  }
}
#endif

private struct TVCardButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Card(configuration: configuration)
  }

  private struct Card: View {
    let configuration: ButtonStyleConfiguration
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
        .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
  }
}

/// The focused chip is white with its label drawn as on a light screen (dark text), grows a little and casts a shadow;
/// the capsule is drawn over the label's own fill (`chipSelection`, `chipGlass`), so focus looks the same on every chip.
private struct TVChipButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Chip(configuration: configuration)
  }

  private struct Chip: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.colorScheme) private var colorScheme
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .environment(\.colorScheme, isFocused ? .light : colorScheme)
        .background { Capsule().fill(Color.white.opacity(isFocused ? 1 : 0)) }
        .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 1.02 : (isFocused ? 1.06 : 1)))
        .shadow(color: .black.opacity(isFocused ? 0.35 : 0), radius: 12, y: 6)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}
#endif

#if os(tvOS)
/// A settings row on its own platter. In focus the platter is white and the label is drawn as on a light screen, so
/// its semantic colours (`primary`, `secondary`) turn dark by themselves.
private struct TVSettingsRowButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Row(configuration: configuration)
  }

  private struct Row: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
      configuration.label
        .environment(\.colorScheme, isFocused ? .light : colorScheme)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .background {
          // The shadow belongs to the platter: on the whole row it would also smudge the text.
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(isFocused ? 1 : 0.1))
            .shadow(color: .black.opacity(isFocused ? 0.4 : 0), radius: 16, y: 8)
        }
        .scaleEffect(isFocused && !configuration.isPressed ? 1.025 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}

private struct TVSettingsToggleStyle: ToggleStyle {
  let on: Text
  let off: Text

  func makeBody(configuration: Configuration) -> some View {
    Button { configuration.isOn.toggle() } label: {
      HStack(spacing: 16) {
        configuration.label
        (configuration.isOn ? on : off).foregroundStyle(.secondary)
      }
    }
    .buttonStyle(TVSettingsRowButtonStyle())
  }
}
#endif

/// The system clipboard where there is one (a TV has none).
public enum PlatformPasteboard {
  @MainActor
  public static func copy(_ text: String) {
#if os(iOS)
    UIPasteboard.general.string = text
#elseif os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
#endif
  }
}

#if os(iOS)
/// Pins the search field under the title when the tab bar is a side rail: a regular-height window with a side inset
/// (on a portrait iPhone the side insets are 0; a landscape iPhone is compact in height and keeps its bottom bar).
private struct SearchFieldPlacement: ViewModifier {
  @Binding var text: String
  @Binding var isPresented: Bool
  let prompt: Text
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var sideInset: CGFloat = 0

  func body(content: Content) -> some View {
    let pinned = horizontalSizeClass == .regular || (verticalSizeClass == .regular && sideInset > 0)
    Group {
      if pinned {
        content.searchable(text: $text, isPresented: $isPresented,
                           placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
      } else {
        content.searchable(text: $text, isPresented: $isPresented, prompt: prompt)
      }
    }
    .onGeometryChange(for: CGFloat.self) { max($0.safeAreaInsets.leading, $0.safeAreaInsets.trailing) } action: {
      sideInset = $0
    }
    // Typing keeps the title and, on an iPad, the tab bar in place (by default an active field hides them).
    .searchPresentationToolbarBehavior(.avoidHidingContent)
  }
}
#endif

private struct ButtonFocusChangeObserver: ViewModifier {
  let action: (Bool) -> Void
  @Environment(\.isFocused) private var isFocused

  func body(content: Content) -> some View {
    content.onChange(of: isFocused) { _, focused in action(focused) }
  }
}

private struct SelectsOnFocus: ViewModifier {
  let isSelected: Bool
  let isEnabled: Bool
  let action: () -> Void
  @Environment(\.isFocused) private var isFocused
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    let settle = metrics.segmentFocusSettle
    // A new id cancels the wait: the focus moved on before it settled.
    content.task(id: settle != nil && isEnabled && isFocused && !isSelected) {
      guard let settle, isEnabled, isFocused, !isSelected else { return }
      try? await Task.sleep(for: .seconds(settle))
      guard !Task.isCancelled else { return }
      action()
    }
  }
}

private struct ButtonFocusObserver: ViewModifier {
  let action: () -> Void
  @Environment(\.isFocused) private var isFocused

  func body(content: Content) -> some View {
    content.onChange(of: isFocused) { _, focused in
      if focused { action() }
    }
  }
}

/// A page opens out of this card's artwork (a TV, see `zoomsOpen`); `artworkLift` marks the place.
public struct ArtworkZoomSource {
  let id: UUID
  let namespace: Namespace.ID

  public init(id: UUID, namespace: Namespace.ID) {
    self.id = id
    self.namespace = namespace
  }
}

public extension EnvironmentValues {
  @Entry var artworkZoomSource: ArtworkZoomSource?
}
