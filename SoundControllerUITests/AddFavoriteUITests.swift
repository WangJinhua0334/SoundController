//
//  AddFavoriteUITests.swift
//  SoundControllerUITests
//

import XCTest

final class AddFavoriteUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAddFavoriteButtonOpensSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITest"]
        app.launch()

        // -UITest 会自动点击状态栏，等待 popover 出现
        let addFavoriteButton = app.buttons["AddFavorite.button"]
        XCTAssertTrue(addFavoriteButton.waitForExistence(timeout: 4), "Add Favorite 按钮应可见")

        addFavoriteButton.tap()

        // Sheet 应显示标题或空状态
        let sheetTitle = app.staticTexts["Add App for Volume Control"]
        let emptyState = app.staticTexts["No apps available to add"]
        let sheetOrEmpty = sheetTitle.waitForExistence(timeout: 2) || emptyState.waitForExistence(timeout: 2)
        XCTAssertTrue(sheetOrEmpty, "Add Favorite 点击后应显示应用列表或空状态")
    }

    @MainActor
    func testAddFavoriteSelectApp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITest"]
        app.launch()

        let addFavoriteButton = app.buttons["AddFavorite.button"]
        guard addFavoriteButton.waitForExistence(timeout: 4) else {
            XCTFail("Add Favorite 按钮未找到")
            return
        }
        addFavoriteButton.tap()

        // 若有可添加的应用，点击第一个并验证 sheet 关闭
        let addAppButtons = app.buttons.containing(NSPredicate(format: "identifier BEGINSWITH 'AddFavorite.app.' AND NOT identifier CONTAINS 'com.apple.'"))
        if addAppButtons.count > 0, addAppButtons.firstMatch.waitForExistence(timeout: 2) {
            addAppButtons.firstMatch.tap()
            // 验证 sheet 已关闭（标题不再可见）
            let sheetClosed = !app.staticTexts["Add App for Volume Control"].exists
            if !sheetClosed {
                _ = app.staticTexts["Add App for Volume Control"].waitForExistence(timeout: 1)
            }
            XCTAssertFalse(app.staticTexts["Add App for Volume Control"].waitForExistence(timeout: 1), "选中应用后 sheet 应关闭")
        }
    }
}
