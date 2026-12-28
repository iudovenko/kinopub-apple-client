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

public extension ToolbarContent {
  /// An item that draws its own glass: the bar puts none around it.
  func plainBarItem() -> some ToolbarContent {
#if os(iOS)
    sharedBackgroundVisibility(.hidden)
#else
    self
#endif
  }
}

public extension View {
  /// A small title in the navigation bar on iOS; a Mac always shows the title in the window toolbar.
  func inlineNavigationTitle() -> some View {
#if os(iOS)
    navigationBarTitleDisplayMode(.inline)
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
}

public extension View {
  /// A capsule chip button (kind segments, «Фильтры», filter and recent-query chips). A TV lifts and lights the
  /// focused one (a clear chip would show no focus otherwise); touch screens keep the plain style.
  @ViewBuilder
  func chipButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVChipButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// An action beside others (a round icon, or a capsule with a name). On a TV a quiet plate of `height`, white with a
  /// dark label in focus: the system styles there draw a platter much bigger than the label, or a white one under a
  /// white icon. The label sets no colour of its own (see `actionLabelColor`). Elsewhere the caller's own style.
  @ViewBuilder
  func actionPlate(round: Bool, height: CGFloat = 60, @ViewBuilder elsewhere: (Self) -> some View) -> some View {
#if os(tvOS)
    buttonStyle(TVActionPlateStyle(round: round, height: height))
#else
    elsewhere(self)
#endif
  }

  /// For a button that deletes or hides. The app's tint is white and reaches into menus, swipe actions and toolbars:
  /// the system then draws only the words red and leaves the icon (or the whole swipe circle) white.
  @ViewBuilder
  func destructiveTint(_ role: ButtonRole? = .destructive) -> some View {
    if role == .destructive { tint(.red) } else { self }
  }

  /// The colour of such an action's label; on a TV its plate decides.
  @ViewBuilder
  func actionLabelColor(_ color: Color) -> some View {
#if os(tvOS)
    self
#else
    foregroundStyle(color)
#endif
  }

  /// «Все ›» of a shelf. In a TV's focus a white capsule with dark text; the label uses semantic colours.
  @ViewBuilder
  func seeAllButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVSeeAllButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// A card that opens something. A TV puts no platter around it: what is marked with `artworkLift` rises, tilts and
  /// shines under the finger, as an icon of the Home Screen. Not the system `.borderless`: it lifts the picture inside
  /// the card as well, which then stretches in its frame.
  @ViewBuilder
  func cardButtonStyle() -> some View {
#if os(tvOS)
    buttonStyle(TVCardButtonStyle())
#else
    buttonStyle(.plain)
#endif
  }

  /// «Loading» everywhere below: a TV has the ring (`LoadingRing`), the petals are tiny on it; elsewhere the system's.
  @ViewBuilder
  func platformProgressStyle() -> some View {
#if os(tvOS)
    progressViewStyle(RingProgressStyle())
#else
    self
#endif
  }

  /// A button that is a row of a system list. A TV's list draws the row's platter and turns its text dark in focus.
  @ViewBuilder
  func listRowButtonStyle() -> some View {
#if os(tvOS)
    self
#else
    buttonStyle(.plain)
#endif
  }

  /// Inside a button's label: runs `action` when that button gets the focus.
  func onButtonFocus(perform action: @escaping () -> Void) -> some View {
    modifier(ButtonFocusObserver(action: action))
  }

  /// The part of a card that rises in a TV's focus (see `cardButtonStyle`), whole: frame, marks and all. On touch
  /// screens the place a page opens out of (`ArtworkZoomSource`).
  @ViewBuilder
  func artworkLift(cornerRadius: CGFloat) -> some View {
#if os(tvOS)
    modifier(TVArtworkLift(cornerRadius: cornerRadius))
#elseif os(iOS)
    modifier(TouchArtworkSource(cornerRadius: cornerRadius))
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

  /// A picker in a form row: a menu. A TV opens the choices as a list with a tick, as its Settings do (inside a
  /// `NavigationStack`); its menu pickers draw the value alone.
  @ViewBuilder
  func menuRowPicker() -> some View {
#if os(tvOS)
    pickerStyle(.navigationLink)
#else
    pickerStyle(.menu)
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

  /// The remote's Play/Pause button while this view has the focus; nil leaves it to the system. Nothing elsewhere.
  @ViewBuilder
  func onPlayButton(_ action: (() -> Void)?) -> some View {
#if os(tvOS)
    onPlayPauseCommand(perform: action)
#else
    self
#endif
  }

  /// The remote's Back button inside this view; nil leaves it to the system. Nothing on touch screens and a Mac.
  @ViewBuilder
  func onBack(_ action: (() -> Void)?) -> some View {
#if os(tvOS)
    onExitCommand(perform: action)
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

  /// Opens out of the card marked with `matchedTransitionSource` (a TV, an iPhone and an iPad); a Mac pushes pages as
  /// usual.
  @ViewBuilder
  func zoomsOpen(from source: some Hashable, in namespace: Namespace.ID) -> some View {
#if !os(macOS)
    navigationTransition(.zoom(sourceID: source, in: namespace))
#else
    self
#endif
  }

  /// The big title that sits on the row of the toolbar buttons (`.inlineLarge`); a TV and a Mac keep their own.
  func inlineLargeTitle() -> some View {
#if os(iOS)
    toolbarTitleDisplayMode(.inlineLarge)
#else
    self
#endif
  }

  /// `.inlineLarge` on a phone, `.inline` elsewhere.
  func inlineLargeTitle(when compact: Bool) -> some View {
#if os(iOS)
    toolbarTitleDisplayMode(compact ? .inlineLarge : .inline)
#else
    self
#endif
  }

  /// iPad: the tab bar turns into a sidebar on request. A TV: the sidebar of the Apple TV app, folded into the
  /// current tab's name in the corner while the focus is in the content; `onTop` keeps a TV's tabs in a bar at the
  /// top centre.
  @ViewBuilder
  func sidebarAdaptableTabs(onTop: Bool = false) -> some View {
#if os(tvOS)
    if onTop { tabViewStyle(.tabBarOnly) } else { tabViewStyle(.sidebarAdaptable) }
#else
    tabViewStyle(.sidebarAdaptable)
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

  /// While the page is at its top its art runs clear under the bar; the system's soft edge comes in once something
  /// scrolls under it. Nothing on a TV and a Mac.
  @ViewBuilder
  func clearTopEdge(_ isClear: Bool) -> some View {
#if os(iOS)
    scrollEdgeEffectHidden(isClear, for: .top)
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

#if os(iOS)
/// The card shrinks a little under the finger, picture and caption together. Before the press is carried out the card
/// says that the page opens out of it (`ArtworkZoomSource.willOpen`), hence a primitive style: it runs the action.
private struct TouchCardButtonStyle: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Card(configuration: configuration)
  }

  private struct Card: View {
    let configuration: PrimitiveButtonStyleConfiguration
    @Environment(\.artworkZoomSource) private var zoom

    var body: some View {
      Button(role: configuration.role) {
        zoom?.willOpen()
        configuration.trigger()
      } label: {
        configuration.label
      }
      .buttonStyle(PressedCardStyle())
    }
  }
}

private struct PressedCardStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.snappy(duration: 0.22), value: configuration.isPressed)
  }
}

private struct TouchArtworkSource: ViewModifier {
  let cornerRadius: CGFloat
  @Environment(\.artworkZoomSource) private var zoom

  func body(content: Content) -> some View {
    if let zoom {
      content.matchedTransitionSource(id: zoom.id, in: zoom.namespace) { source in
        source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      }
    } else {
      content
    }
  }
}
#endif

#if os(tvOS)
/// The capsule goes around the label without moving it: unfocused, the text ends at the screen's margin.
private struct TVSeeAllButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Link(configuration: configuration)
  }

  private struct Link: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
      configuration.label
        .environment(\.colorScheme, isFocused ? .light : colorScheme)
        .background {
          // The label has 12 pt of its own on the left.
          Capsule().fill(Color.white.opacity(isFocused ? 1 : 0))
            .padding(EdgeInsets(top: -8, leading: -12, bottom: -8, trailing: -24))
        }
        .scaleEffect(configuration.isPressed ? 1 : (isFocused ? 1.05 : 1))
        .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 12, y: 6)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}

private struct TVCardButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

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

private struct TVActionPlateStyle: ButtonStyle {
  let round: Bool
  let height: CGFloat

  func makeBody(configuration: Configuration) -> some View {
    Plate(configuration: configuration, round: round, height: height)
  }

  private struct Plate: View {
    let configuration: ButtonStyleConfiguration
    let round: Bool
    let height: CGFloat
    @Environment(\.isFocused) private var isFocused

    var body: some View {
      configuration.label
        .foregroundStyle(isFocused ? Color.black : Color.white)
        .padding(.horizontal, round ? 0 : 24)
        .frame(width: round ? height : nil, height: height)
        .background(Color.white.opacity(isFocused ? 1 : 0.18), in: Capsule())
        .scaleEffect(configuration.isPressed ? 1 : (isFocused ? 1.06 : 1))
        .shadow(color: .black.opacity(isFocused ? 0.35 : 0), radius: isFocused ? 12 : 0, y: isFocused ? 6 : 0)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}

/// The focused chip grows a little, gets a light fill behind its label and a shadow.
private struct TVChipButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Chip(configuration: configuration)
  }

  private struct Chip: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
      configuration.label
        .background(Capsule().fill(Color.white.opacity(isFocused ? 0.22 : 0)))
        .scaleEffect(configuration.isPressed ? 1.02 : (isFocused ? 1.08 : 1))
        .shadow(color: .black.opacity(isFocused ? 0.4 : 0), radius: 12, y: 6)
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

private struct ButtonFocusObserver: ViewModifier {
  let action: () -> Void
  @Environment(\.isFocused) private var isFocused

  func body(content: Content) -> some View {
    content.onChange(of: isFocused) { _, focused in
      if focused { action() }
    }
  }
}

/// A page opens out of this card's artwork (see `zoomsOpen`); `artworkLift` marks the place.
public struct ArtworkZoomSource {
  let id: UUID
  let namespace: Namespace.ID
  /// The card is pressed; its page is about to open. (A TV knows the card by its focus.)
  let willOpen: @MainActor () -> Void

  public init(id: UUID, namespace: Namespace.ID, willOpen: @escaping @MainActor () -> Void = {}) {
    self.id = id
    self.namespace = namespace
    self.willOpen = willOpen
  }
}

public extension EnvironmentValues {
  @Entry var artworkZoomSource: ArtworkZoomSource?
}
