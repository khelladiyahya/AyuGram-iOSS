import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import ItemListUI
import SGItemListUI
import SGSimpleSettings
import SGStrings

private enum AyuChatListLookSection: Int32, SGItemListSection { case preview, gradient, colors, style, speed, presets, saved, media, visibility, dim, blur, rows, reset }
private enum AyuChatListLookToggle: Hashable { case gradient, animated, enabled, motion }
private enum AyuChatListLookSlider: Hashable { case dim, blur, rows, speed }
private enum AyuChatListLookAction: Hashable { case addColor, removeColor, setAngle(Int), save, photo, video, reset, color(Int), preset(Int), saved(Int) }
private enum AyuChatListLookUnused: Hashable { case unused }
private typealias AyuChatListLookArguments = SGItemListArguments<AyuChatListLookToggle, AyuChatListLookSlider, AyuChatListLookUnused, AyuChatListLookUnused, AyuChatListLookAction>
private typealias AyuChatListLookSettingEntry = SGItemListUIEntry<AyuChatListLookSection, AyuChatListLookToggle, AyuChatListLookSlider, AyuChatListLookUnused, AyuChatListLookUnused, AyuChatListLookAction>

private let ayuChatListSavedLimit = 28

private func ayuGradientSwatch(_ colors: [UInt32], angle: Double) -> UIImage {
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { context in
        let rect = CGRect(origin: .zero, size: size)
        UIBezierPath(roundedRect: rect, cornerRadius: 7.0).addClip()
        let cgColors = colors.map { UIColor(rgb: $0).cgColor } as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) else {
            return
        }
        let radians = angle * .pi / 180.0
        let dx = CGFloat(sin(radians)) * size.width * 0.5
        let dy = CGFloat(-cos(radians)) * size.height * 0.5
        let center = CGPoint(x: rect.midX, y: rect.midY)
        context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: center.x - dx, y: center.y - dy), end: CGPoint(x: center.x + dx, y: center.y + dy), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}

private func ayuHexString(_ value: UInt32) -> String {
    return "#" + String(format: "%06X", value & 0xFFFFFF)
}

private enum AyuChatListLookEntry: ItemListNodeEntry {
    case preview(AyuGramAppearanceSettings)
    case setting(AyuChatListLookSettingEntry)
    case color(Int, Int, String, UInt32)
    case angle(Int, Double, String, String)
    case gradientOption(Int, AyuChatListLookSection, Int, String, [UInt32], Double, Bool)

    var section: ItemListSectionId {
        switch self {
        case .preview:
            return AyuChatListLookSection.preview.rawValue
        case let .setting(value):
            return value.section
        case .color:
            return AyuChatListLookSection.colors.rawValue
        case .angle:
            return AyuChatListLookSection.style.rawValue
        case let .gradientOption(_, section, _, _, _, _, _):
            return section.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case .preview:
            return 0
        case let .setting(value):
            return value.stableId
        case let .color(id, _, _, _):
            return id
        case let .angle(id, _, _, _):
            return id
        case let .gradientOption(id, _, _, _, _, _, _):
            return id
        }
    }

    static func < (lhs: AyuChatListLookEntry, rhs: AyuChatListLookEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        switch self {
        case let .preview(settings):
            return AyuGramAppearancePreviewItem(data: presentationData, scope: .chatList, settings: settings, sectionId: self.section)
        case let .setting(value):
            return value.item(presentationData: presentationData, arguments: arguments)
        case let .color(_, index, title, value):
            let args = arguments as! AyuChatListLookArguments
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: ayuHexString(value), labelStyle: .color(UIColor(rgb: value)), sectionId: self.section, style: .blocks, action: {
                args.action(.color(index))
            }, tag: AyuChatListColorTag(index: index))
        case let .angle(_, angle, title, hint):
            let args = arguments as! AyuChatListLookArguments
            return AyuGramParticleDirectionItem(data: presentationData, direction: angle, sectionId: self.section, title: title, hint: hint, allowsAuto: false, updated: { value in
                if let value {
                    args.action(.setAngle(Int(value.rounded())))
                }
            })
        case let .gradientOption(_, section, index, title, colors, angle, selected):
            let args = arguments as! AyuChatListLookArguments
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGradientSwatch(colors, angle: angle), title: title, label: selected ? "✓" : "", sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                if section == .saved {
                    args.action(.saved(index))
                } else {
                    args.action(.preset(index))
                }
            })
        }
    }
}

private struct AyuChatListColorTag: ItemListItemTag {
    let index: Int

    func isEqual(to other: ItemListItemTag) -> Bool {
        if let other = other as? AyuChatListColorTag {
            return other.index == self.index
        }
        return false
    }
}

@available(iOS 14.0, *)
private final class AyuChatListColorPicker: NSObject, UIColorPickerViewControllerDelegate, UIPopoverPresentationControllerDelegate {
    let index: Int
    let completion: (Int, UIColor) -> Void

    init(index: Int, completion: @escaping (Int, UIColor) -> Void) {
        self.index = index
        self.completion = completion
        super.init()
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        self.completion(self.index, viewController.selectedColor)
    }

    @available(iOS 15.0, *)
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        if !continuously {
            self.completion(self.index, color)
        }
    }

    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        return .none
    }
}

private func ayuUpdateGradient(_ f: (inout AyuGramChatListGradient) -> Void) {
    AyuGramAppearance.shared.updateForScope(.chatList) { settings in
        var gradient = settings.gradient ?? AyuGramChatListGradient.presets[0]
        f(&gradient)
        gradient.name = nil
        settings.gradient = gradient
        settings.gradientEnabled = true
        settings.chatList = true
    }
}

private func ayuRandomGradientColor() -> UInt32 {
    let color = UIColor(hue: CGFloat.random(in: 0.0 ..< 1.0), saturation: CGFloat.random(in: 0.5 ... 0.9), brightness: CGFloat.random(in: 0.55 ... 0.95), alpha: 1.0)
    return color.rgb
}

public func ayuGramChatListLookController(context: AccountContext) -> ViewController {
    let mediaPicker = AyuGramAppearanceMediaChooser(context: context, scope: .chatList)
    var presentNative: ((UIViewController) -> Void)?
    var colorPickerDelegate: NSObject?
    var colorAnchor: ((Int) -> UIView?)?
    let changes = Signal<Int, NoError> { subscriber in
        subscriber.putNext(0)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramAppearance.didChange, object: nil, queue: .main) { _ in subscriber.putNext(0) }
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    let arguments = AyuChatListLookArguments(context: context, setBoolValue: { key, value in
        AyuGramAppearance.shared.updateForScope(.chatList) { settings in
            switch key {
            case .gradient:
                if value && settings.gradient?.isValid != true {
                    settings.gradient = AyuGramChatListGradient.presets[0]
                }
                if value {
                    settings.chatList = true
                }
                settings.gradientEnabled = value
            case .animated:
                if var gradient = settings.gradient {
                    gradient.animated = value
                    settings.gradient = gradient
                }
            case .enabled:
                settings.chatList = value
            case .motion:
                settings.animateVideo = value
            }
        }
    }, updateSliderValue: { key, value in
        AyuGramAppearance.shared.updateForScope(.chatList) { settings in
            switch key {
            case .dim:
                if settings.chatList && settings.activeGradient != nil {
                    settings.gradientDim = Float(value) / 100
                } else {
                    settings.dim = Float(value) / 100
                }
            case .speed:
                if var gradient = settings.gradient {
                    gradient.speed = Double(value) / 100
                    settings.gradient = gradient
                }
            case .blur:
                settings.blur = Float(value) / 100
            case .rows:
                settings.rowOpacity = Float(value) / 100
            }
        }
    }, action: { action in
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        switch action {
        case .addColor:
            ayuUpdateGradient { gradient in
                if gradient.colors.count < AyuGramChatListGradient.maxColors {
                    gradient.colors.append(ayuRandomGradientColor())
                }
            }
        case .removeColor:
            ayuUpdateGradient { gradient in
                if gradient.colors.count > 2 {
                    gradient.colors.removeLast()
                }
            }
        case let .setAngle(value):
            ayuUpdateGradient { gradient in
                gradient.angle = Double(((value % 360) + 360) % 360)
            }
        case .save:
            let settings = AyuGramAppearance.shared.settings
            guard let gradient = settings.gradient, gradient.isValid else {
                return
            }
            AyuGramAppearance.shared.update { settings in
                var saved = settings.savedGradients ?? []
                var item = gradient
                item.name = nil
                if !saved.contains(where: { $0.colors == item.colors && $0.angle == item.angle }) {
                    saved.append(item)
                }
                if saved.count > ayuChatListSavedLimit {
                    saved.removeFirst(saved.count - ayuChatListSavedLimit)
                }
                settings.savedGradients = saved
            }
        case let .color(index):
            let current = AyuGramAppearance.shared.settings.gradient?.colors ?? []
            guard index < current.count else {
                return
            }
            let apply: (Int, UIColor) -> Void = { index, color in
                let value = color.rgb
                ayuUpdateGradient { gradient in
                    if index < gradient.colors.count {
                        gradient.colors[index] = value
                    }
                }
            }
            if #available(iOS 14.0, *) {
                let picker = UIColorPickerViewController()
                picker.supportsAlpha = false
                picker.selectedColor = UIColor(rgb: current[index])
                let delegate = AyuChatListColorPicker(index: index, completion: apply)
                colorPickerDelegate = delegate
                picker.delegate = delegate
                picker.modalPresentationStyle = .popover
                picker.preferredContentSize = CGSize(width: 320.0, height: 440.0)
                if let popover = picker.popoverPresentationController {
                    popover.delegate = delegate
                    if let anchor = colorAnchor?(index) {
                        popover.sourceView = anchor
                        popover.sourceRect = anchor.bounds
                        popover.permittedArrowDirections = [.up, .down]
                    }
                }
                presentNative?(picker)
            } else {
                let alert = UIAlertController(title: i18n("Ayu.ChatList.Color", locale), message: nil, preferredStyle: .alert)
                alert.addTextField(configurationHandler: { field in
                    field.text = ayuHexString(current[index])
                    field.autocapitalizationType = .allCharacters
                })
                alert.addAction(UIAlertAction(title: data.strings.Common_Cancel, style: .cancel))
                alert.addAction(UIAlertAction(title: data.strings.Common_OK, style: .default, handler: { [weak alert] _ in
                    guard let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespaces), let color = UIColor(hexString: text) else {
                        return
                    }
                    apply(index, color)
                }))
                presentNative?(alert)
            }
        case let .preset(index):
            guard index < AyuGramChatListGradient.presets.count else {
                return
            }
            let preset = AyuGramChatListGradient.presets[index]
            ayuUpdateGradient { gradient in
                let animated = gradient.animated
                gradient = preset
                gradient.animated = animated
            }
        case let .saved(index):
            let saved = AyuGramAppearance.shared.settings.savedGradients ?? []
            guard index < saved.count else {
                return
            }
            let item = saved[index]
            let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: i18n("Ayu.ChatList.ApplyGradient", locale), style: .default, handler: { _ in
                ayuUpdateGradient { gradient in
                    let animated = gradient.animated
                    gradient = item
                    gradient.animated = animated
                }
            }))
            sheet.addAction(UIAlertAction(title: data.strings.Common_Delete, style: .destructive, handler: { _ in
                AyuGramAppearance.shared.update { settings in
                    var list = settings.savedGradients ?? []
                    if let position = list.firstIndex(where: { $0.colors == item.colors && $0.angle == item.angle }) {
                        list.remove(at: position)
                    }
                    settings.savedGradients = list.isEmpty ? nil : list
                }
            }))
            sheet.addAction(UIAlertAction(title: data.strings.Common_Cancel, style: .cancel))
            presentNative?(sheet)
        case .photo:
            mediaPicker.choose(video: false)
        case .video:
            mediaPicker.choose(video: true)
        case .reset:
            AyuGramAppearance.shared.reset(scope: .chatList)
        }
    })
    let signal = combineLatest(context.sharedContext.presentationData, changes)
    |> deliverOnMainQueue
    |> map { data, _ -> (ItemListControllerState, (ItemListNodeState, AyuChatListLookArguments)) in
        let settings = AyuGramAppearance.shared.effectiveSettings(for: .chatList)
        let locale = data.strings.baseLanguageCode
        let gradientOn = settings.gradientEnabled == true && settings.gradient?.isValid == true
        let gradientShown = settings.gradient?.isValid == true || gradientOn
        let gradientActive = settings.chatList && settings.activeGradient != nil
        let gradient = settings.gradient ?? AyuGramChatListGradient.presets[0]
        var custom: [AyuChatListLookEntry] = [.preview(settings)]
        var entries: [AyuChatListLookSettingEntry] = [
            .header(id: 1, section: .gradient, text: i18n("Ayu.ChatList.Gradient", locale), badge: nil),
            .toggle(id: 2, section: .gradient, settingName: .gradient, value: gradientOn, text: i18n("Ayu.ChatList.UseGradient", locale), enabled: true),
            .notice(id: 3, section: .gradient, text: i18n("Ayu.ChatList.GradientInfo", locale))
        ]
        if gradientShown {
            entries.append(.header(id: 10, section: .colors, text: i18n("Ayu.ChatList.Colors", locale), badge: nil))
            for (index, color) in gradient.colors.prefix(AyuGramChatListGradient.maxColors).enumerated() {
                custom.append(.color(11 + index, index, i18n("Ayu.ChatList.Color", locale) + " " + String(index + 1), color))
            }
            if gradient.colors.count < AyuGramChatListGradient.maxColors {
                entries.append(.action(id: 20, section: .colors, actionType: .addColor, text: i18n("Ayu.ChatList.AddColor", locale), kind: .generic))
            }
            if gradient.colors.count > 2 {
                entries.append(.action(id: 21, section: .colors, actionType: .removeColor, text: i18n("Ayu.ChatList.RemoveColor", locale), kind: .destructive))
            }
            entries += [
                .header(id: 30, section: .style, text: i18n("Ayu.ChatList.Style", locale), badge: nil),
                .toggle(id: 32, section: .style, settingName: .animated, value: gradient.animated, text: i18n("Ayu.ChatList.Animated", locale), enabled: true),
                .action(id: 34, section: .style, actionType: .save, text: i18n("Ayu.ChatList.SaveGradient", locale), kind: .generic)
            ]
            custom.append(.angle(31, gradient.angle, i18n("Ayu.ChatList.Angle", locale), i18n("Ayu.ChatList.AngleHint", locale)))
            if gradient.animated {
                entries += [
                    .header(id: 36, section: .speed, text: i18n("Ayu.ChatList.Speed", locale), badge: nil),
                    .rangedPercentageSlider(id: 37, section: .speed, settingName: .speed, value: Int32((gradient.resolvedSpeed * 100).rounded()), minimum: 25, maximum: 300)
                ]
            }
            entries.append(.header(id: 40, section: .presets, text: i18n("Ayu.ChatList.Presets", locale), badge: nil))
            for (index, preset) in AyuGramChatListGradient.presets.enumerated() {
                let selected = preset.colors == gradient.colors && preset.angle == gradient.angle
                custom.append(.gradientOption(41 + index, .presets, index, preset.name ?? String(index + 1), preset.colors, preset.angle, selected))
            }
            let saved = settings.savedGradients ?? []
            if !saved.isEmpty {
                entries.append(.header(id: 50, section: .saved, text: i18n("Ayu.ChatList.MyGradients", locale), badge: nil))
                for (index, item) in saved.prefix(ayuChatListSavedLimit).enumerated() {
                    let selected = item.colors == gradient.colors && item.angle == gradient.angle
                    custom.append(.gradientOption(51 + index, .saved, index, i18n("Ayu.ChatList.MyGradient", locale) + " " + String(index + 1), item.colors, item.angle, selected))
                }
                entries.append(.notice(id: 99, section: .saved, text: i18n("Ayu.ChatList.MyGradientsInfo", locale)))
            }
        }
        entries += [
            .header(id: 100, section: .media, text: i18n("Ayu.ChatListBackground", locale), badge: nil),
            .action(id: 101, section: .media, actionType: .photo, text: data.strings.Common_ChoosePhoto, kind: .generic),
            .action(id: 102, section: .media, actionType: .video, text: i18n("Ayu.ChooseVideo", locale), kind: .generic),
            .toggle(id: 103, section: .visibility, settingName: .enabled, value: settings.chatList, text: i18n("Ayu.ShowBackground", locale), enabled: true)
        ]
        if !gradientOn {
            entries.append(.toggle(id: 104, section: .visibility, settingName: .motion, value: settings.animateVideo, text: data.strings.WallpaperPreview_Motion, enabled: settings.isVideo))
        }
        entries += [
            .header(id: 105, section: .dim, text: i18n("Ayu.BackgroundDimming", locale), badge: nil),
            .rangedPercentageSlider(id: 106, section: .dim, settingName: .dim, value: Int32(((gradientActive ? settings.resolvedGradientDim : settings.dim) * 100).rounded()), minimum: gradientActive ? 0 : 20, maximum: 90)
        ]
        if !gradientOn {
            entries += [
                .header(id: 107, section: .blur, text: data.strings.WallpaperPreview_Blurred, badge: nil),
                .rangedPercentageSlider(id: 108, section: .blur, settingName: .blur, value: Int32((settings.blur * 100).rounded()), minimum: 0, maximum: 100)
            ]
        }
        entries += [
            .header(id: 109, section: .rows, text: i18n("Ayu.RowOpacity", locale), badge: nil),
            .rangedPercentageSlider(id: 110, section: .rows, settingName: .rows, value: Int32((settings.rowOpacity * 100).rounded()), minimum: 35, maximum: 100),
            .action(id: 111, section: .reset, actionType: .reset, text: data.strings.AutoDownloadSettings_Reset, kind: .destructive)
        ]
        let all = (custom + entries.map(AyuChatListLookEntry.setting)).sorted(by: { $0.stableId < $1.stableId })
        let state = ItemListControllerState(presentationData: ItemListPresentationData(data), title: .text(i18n("Ayu.ChatList.Title", locale)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: data.strings.Common_Back))
        return (state, (ItemListNodeState(presentationData: ItemListPresentationData(data), entries: all, style: .blocks), arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    mediaPicker.controller = controller
    presentNative = { [weak controller] next in
        guard let controller else {
            return
        }
        if let popover = next.popoverPresentationController, popover.sourceView == nil {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1.0, height: 1.0)
            popover.permittedArrowDirections = []
        }
        controller.present(next, animated: true)
    }
    colorAnchor = { [weak controller] index in
        var result: UIView?
        controller?.forEachItemNode { node in
            if let node = node as? ItemListDisclosureItemNode, let tag = node.tag as? AyuChatListColorTag, tag.index == index {
                result = node.view
            }
        }
        return result
    }
    controller.didDisappear = { _ in
        let _ = colorPickerDelegate
    }
    return controller
}
