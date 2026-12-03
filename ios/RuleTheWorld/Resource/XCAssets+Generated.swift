// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

#if os(macOS)
  import AppKit
#elseif os(iOS)
  import UIKit
#elseif os(tvOS) || os(watchOS)
  import UIKit
#endif
#if canImport(SwiftUI)
  import SwiftUI
#endif

// Deprecated typealiases
@available(*, deprecated, renamed: "ColorAsset.Color", message: "This typealias will be removed in SwiftGen 7.0")
internal typealias AssetColorTypeAlias = ColorAsset.Color
@available(*, deprecated, renamed: "ImageAsset.Image", message: "This typealias will be removed in SwiftGen 7.0")
internal typealias AssetImageTypeAlias = ImageAsset.Image

// swiftlint:disable superfluous_disable_command file_length implicit_return

// MARK: - Asset Catalogs

// swiftlint:disable identifier_name line_length nesting type_body_length type_name
internal enum Asset {
  internal static let accentColor = ColorAsset(name: "AccentColor")
  internal static let chestCommon = ImageAsset(name: "ChestCommon")
  internal static let chestEpic = ImageAsset(name: "ChestEpic")
  internal static let chestRare = ImageAsset(name: "ChestRare")
  internal static let coin = ImageAsset(name: "Coin")
  internal enum Corner {
    internal static let cornerBraidedGold = ImageAsset(name: "CornerBraidedGold")
    internal static let cornerBronze = ImageAsset(name: "CornerBronze")
    internal static let cornerBrushedSteel = ImageAsset(name: "CornerBrushedSteel")
    internal static let cornerCopperPatina = ImageAsset(name: "CornerCopperPatina")
    internal static let cornerDarkSteel = ImageAsset(name: "CornerDarkSteel")
    internal static let cornerGold = ImageAsset(name: "CornerGold")
    internal static let cornerHexSteel = ImageAsset(name: "CornerHexSteel")
    internal static let cornerLionShield = ImageAsset(name: "CornerLionShield")
    internal static let cornerPolishedSilver = ImageAsset(name: "CornerPolishedSilver")
    internal static let cornerRivetedSteel = ImageAsset(name: "CornerRivetedSteel")
    internal static let cornerRubyFiligree = ImageAsset(name: "CornerRubyFiligree")
    internal static let cornerRustyIron = ImageAsset(name: "CornerRustyIron")
  }
  internal static let emblemAnchor = ImageAsset(name: "EmblemAnchor")
  internal static let emblemCompassRose = ImageAsset(name: "EmblemCompassRose")
  internal static let emblemGauntlet = ImageAsset(name: "EmblemGauntlet")
  internal static let emblemHourglass = ImageAsset(name: "EmblemHourglass")
  internal static let emblemLightning = ImageAsset(name: "EmblemLightning")
  internal static let emblemLion = ImageAsset(name: "EmblemLion")
  internal static let emblemPaw = ImageAsset(name: "EmblemPaw")
  internal static let emblemPirate = ImageAsset(name: "EmblemPirate")
  internal static let emblemPotion = ImageAsset(name: "EmblemPotion")
  internal static let emblemRamSkull = ImageAsset(name: "EmblemRamSkull")
  internal static let emblemRoyalCrown = ImageAsset(name: "EmblemRoyalCrown")
  internal static let emblemStarBadge = ImageAsset(name: "EmblemStarBadge")
  internal static let emblemSummit = ImageAsset(name: "EmblemSummit")
  internal static let emblemTome = ImageAsset(name: "EmblemTome")
  internal static let emblemWave = ImageAsset(name: "EmblemWave")
  internal static let emblemWingedHelm = ImageAsset(name: "EmblemWingedHelm")
  internal static let googleLogo = ImageAsset(name: "GoogleLogo")
  internal static let hexOwned = ImageAsset(name: "HexOwned")
  internal static let hexVisited = ImageAsset(name: "HexVisited")
  internal static let locationPermissionBackground = ImageAsset(name: "LocationPermissionBackground")
  internal static let locationPermissionCompass = ImageAsset(name: "LocationPermissionCompass")
  internal static let loginBackground = ImageAsset(name: "LoginBackground")
  internal static let onboardingCapture = ImageAsset(name: "OnboardingCapture")
  internal static let onboardingExplore = ImageAsset(name: "OnboardingExplore")
  internal static let onboardingManeuver = ImageAsset(name: "OnboardingManeuver")
  internal enum Maneuver {
    internal static let maneuverAttack = ImageAsset(name: "ManeuverAttack")
    internal static let maneuverExploration = ImageAsset(name: "ManeuverExploration")
    internal static let maneuverFortification = ImageAsset(name: "ManeuverFortification")
    internal static let maneuverInfiltrate = ImageAsset(name: "ManeuverInfiltrate")
  }
  internal static let rankAmbassador = ImageAsset(name: "RankAmbassador")
  internal static let rankBaron = ImageAsset(name: "RankBaron")
  internal static let rankBaronet = ImageAsset(name: "RankBaronet")
  internal static let rankBurgess = ImageAsset(name: "RankBurgess")
  internal static let rankCastellan = ImageAsset(name: "RankCastellan")
  internal static let rankChancellor = ImageAsset(name: "RankChancellor")
  internal static let rankCitizen = ImageAsset(name: "RankCitizen")
  internal static let rankConsul = ImageAsset(name: "RankConsul")
  internal static let rankCouncillor = ImageAsset(name: "RankCouncillor")
  internal static let rankCount = ImageAsset(name: "RankCount")
  internal static let rankCrofter = ImageAsset(name: "RankCrofter")
  internal static let rankDeputyMayor = ImageAsset(name: "RankDeputyMayor")
  internal static let rankDuke = ImageAsset(name: "RankDuke")
  internal static let rankEarl = ImageAsset(name: "RankEarl")
  internal static let rankEmissary = ImageAsset(name: "RankEmissary")
  internal static let rankEmperor = ImageAsset(name: "RankEmperor")
  internal static let rankEnvoy = ImageAsset(name: "RankEnvoy")
  internal static let rankExplorer = ImageAsset(name: "RankExplorer")
  internal static let rankFreeholder = ImageAsset(name: "RankFreeholder")
  internal static let rankHighChancellor = ImageAsset(name: "RankHighChancellor")
  internal static let rankHighLord = ImageAsset(name: "RankHighLord")
  internal static let rankHighRegent = ImageAsset(name: "RankHighRegent")
  internal static let rankKing = ImageAsset(name: "RankKing")
  internal static let rankKnight = ImageAsset(name: "RankKnight")
  internal static let rankLegate = ImageAsset(name: "RankLegate")
  internal static let rankLocal = ImageAsset(name: "RankLocal")
  internal static let rankLord = ImageAsset(name: "RankLord")
  internal static let rankLordParamount = ImageAsset(name: "RankLordParamount")
  internal static let rankMarquis = ImageAsset(name: "RankMarquis")
  internal static let rankMayor = ImageAsset(name: "RankMayor")
  internal static let rankOverlord = ImageAsset(name: "RankOverlord")
  internal static let rankPathfinder = ImageAsset(name: "RankPathfinder")
  internal static let rankPioneer = ImageAsset(name: "RankPioneer")
  internal static let rankPrefect = ImageAsset(name: "RankPrefect")
  internal static let rankPrince = ImageAsset(name: "RankPrince")
  internal static let rankProconsul = ImageAsset(name: "RankProconsul")
  internal static let rankSettler = ImageAsset(name: "RankSettler")
  internal static let rankSheriff = ImageAsset(name: "RankSheriff")
  internal static let rankSquire = ImageAsset(name: "RankSquire")
  internal static let rankSteward = ImageAsset(name: "RankSteward")
  internal static let rankTenant = ImageAsset(name: "RankTenant")
  internal static let rankThane = ImageAsset(name: "RankThane")
  internal static let rankTrailblazer = ImageAsset(name: "RankTrailblazer")
  internal static let rankViceroy = ImageAsset(name: "RankViceroy")
  internal static let rankViscount = ImageAsset(name: "RankViscount")
  internal static let rankVisitor = ImageAsset(name: "RankVisitor")
  internal static let rankVoyager = ImageAsset(name: "RankVoyager")
  internal static let rankWanderer = ImageAsset(name: "RankWanderer")
  internal static let rankWarden = ImageAsset(name: "RankWarden")
  internal static let rankWayfarer = ImageAsset(name: "RankWayfarer")
  internal static let rankYeoman = ImageAsset(name: "RankYeoman")
  internal static let scrollBanner = ImageAsset(name: "ScrollBanner")
  internal static let shop = ImageAsset(name: "Shop")
  internal static let titleRibbon = ImageAsset(name: "TitleRibbon")
  internal static let mascotHalf = ImageAsset(name: "mascot-half")
}
// swiftlint:enable identifier_name line_length nesting type_body_length type_name

// MARK: - Implementation Details

internal final class ColorAsset {
  internal fileprivate(set) var name: String

  #if os(macOS)
  internal typealias Color = NSColor
  #elseif os(iOS) || os(tvOS) || os(watchOS)
  internal typealias Color = UIColor
  #endif

  @available(iOS 11.0, tvOS 11.0, watchOS 4.0, macOS 10.13, *)
  internal private(set) lazy var color: Color = {
    guard let color = Color(asset: self) else {
      fatalError("Unable to load color asset named \(name).")
    }
    return color
  }()

  #if os(iOS) || os(tvOS)
  @available(iOS 11.0, tvOS 11.0, *)
  internal func color(compatibleWith traitCollection: UITraitCollection) -> Color {
    let bundle = BundleToken.bundle
    guard let color = Color(named: name, in: bundle, compatibleWith: traitCollection) else {
      fatalError("Unable to load color asset named \(name).")
    }
    return color
  }
  #endif

  #if canImport(SwiftUI)
  @available(iOS 13.0, tvOS 13.0, watchOS 6.0, macOS 10.15, *)
  internal private(set) lazy var swiftUIColor: SwiftUI.Color = {
    SwiftUI.Color(asset: self)
  }()
  #endif

  fileprivate init(name: String) {
    self.name = name
  }
}

internal extension ColorAsset.Color {
  @available(iOS 11.0, tvOS 11.0, watchOS 4.0, macOS 10.13, *)
  convenience init?(asset: ColorAsset) {
    let bundle = BundleToken.bundle
    #if os(iOS) || os(tvOS)
    self.init(named: asset.name, in: bundle, compatibleWith: nil)
    #elseif os(macOS)
    self.init(named: NSColor.Name(asset.name), bundle: bundle)
    #elseif os(watchOS)
    self.init(named: asset.name)
    #endif
  }
}

#if canImport(SwiftUI)
@available(iOS 13.0, tvOS 13.0, watchOS 6.0, macOS 10.15, *)
internal extension SwiftUI.Color {
  init(asset: ColorAsset) {
    let bundle = BundleToken.bundle
    self.init(asset.name, bundle: bundle)
  }
}
#endif

internal struct ImageAsset {
  internal fileprivate(set) var name: String

  #if os(macOS)
  internal typealias Image = NSImage
  #elseif os(iOS) || os(tvOS) || os(watchOS)
  internal typealias Image = UIImage
  #endif

  @available(iOS 8.0, tvOS 9.0, watchOS 2.0, macOS 10.7, *)
  internal var image: Image {
    let bundle = BundleToken.bundle
    #if os(iOS) || os(tvOS)
    let image = Image(named: name, in: bundle, compatibleWith: nil)
    #elseif os(macOS)
    let name = NSImage.Name(self.name)
    let image = (bundle == .main) ? NSImage(named: name) : bundle.image(forResource: name)
    #elseif os(watchOS)
    let image = Image(named: name)
    #endif
    guard let result = image else {
      fatalError("Unable to load image asset named \(name).")
    }
    return result
  }

  #if os(iOS) || os(tvOS)
  @available(iOS 8.0, tvOS 9.0, *)
  internal func image(compatibleWith traitCollection: UITraitCollection) -> Image {
    let bundle = BundleToken.bundle
    guard let result = Image(named: name, in: bundle, compatibleWith: traitCollection) else {
      fatalError("Unable to load image asset named \(name).")
    }
    return result
  }
  #endif

  #if canImport(SwiftUI)
  @available(iOS 13.0, tvOS 13.0, watchOS 6.0, macOS 10.15, *)
  internal var swiftUIImage: SwiftUI.Image {
    SwiftUI.Image(asset: self)
  }
  #endif
}

internal extension ImageAsset.Image {
  @available(iOS 8.0, tvOS 9.0, watchOS 2.0, *)
  @available(macOS, deprecated,
    message: "This initializer is unsafe on macOS, please use the ImageAsset.image property")
  convenience init?(asset: ImageAsset) {
    #if os(iOS) || os(tvOS)
    let bundle = BundleToken.bundle
    self.init(named: asset.name, in: bundle, compatibleWith: nil)
    #elseif os(macOS)
    self.init(named: NSImage.Name(asset.name))
    #elseif os(watchOS)
    self.init(named: asset.name)
    #endif
  }
}

#if canImport(SwiftUI)
@available(iOS 13.0, tvOS 13.0, watchOS 6.0, macOS 10.15, *)
internal extension SwiftUI.Image {
  init(asset: ImageAsset) {
    let bundle = BundleToken.bundle
    self.init(asset.name, bundle: bundle)
  }

  init(asset: ImageAsset, label: Text) {
    let bundle = BundleToken.bundle
    self.init(asset.name, bundle: bundle, label: label)
  }

  init(decorative asset: ImageAsset) {
    let bundle = BundleToken.bundle
    self.init(decorative: asset.name, bundle: bundle)
  }
}
#endif

// swiftlint:disable convenience_type
private final class BundleToken {
  static let bundle: Bundle = {
    #if SWIFT_PACKAGE
    return Bundle.module
    #else
    return Bundle(for: BundleToken.self)
    #endif
  }()
}
// swiftlint:enable convenience_type
