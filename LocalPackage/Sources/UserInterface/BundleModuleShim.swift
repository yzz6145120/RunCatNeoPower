// 本机只有 Command Line Tools（没有 Xcode 的 actool / xcstringstool），
// 资源直接复用已安装 RunCatNeo.app 里编译好的 .bundle，这里补齐编译期符号。
import AppKit
import Foundation
import SwiftUI

extension Bundle {
    static let module: Bundle = {
        if let url = Bundle.main.url(forResource: "LocalPackage_UserInterface", withExtension: "bundle"),
           let bundle = Bundle(url: url) {
            return bundle
        }
        return .main
    }()
}

extension ImageResource {
    static let activityMonitor = ImageResource(name: "activityMonitor", bundle: .module)
    static let cocoaPowder = ImageResource(name: "cocoaPowder", bundle: .module)
    static let runcat = ImageResource(name: "runcat", bundle: .module)
    static let sleepingCat = ImageResource(name: "sleepingCat", bundle: .module)
}

extension ColorResource {
    static let desktop = ColorResource(name: "desktop", bundle: .module)
    static let focus = ColorResource(name: "focus", bundle: .module)
    static let menubar = ColorResource(name: "menubar", bundle: .module)
}
