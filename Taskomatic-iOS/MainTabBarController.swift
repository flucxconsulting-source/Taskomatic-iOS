//
//  MainTabBarController.swift
//  Taskomatic-iOS
//
//  Applies EN/ES localized tab bar titles at runtime.
//

import UIKit

class MainTabBarController: UITabBarController {

    override func viewDidLoad() {
        super.viewDidLoad()
        if let items = tabBar.items, items.count >= 3 {
            items[0].title = L("tab.tasks")
            items[1].title = L("tab.devices")
            items[2].title = L("tab.settings")
        }
    }
}
