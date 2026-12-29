// SPDX-License-Identifier: GPL-3.0-only
// StepsyUITests.swift - Real XCUITests exercising dashboard, step editing, pause, charts, reports, goals, settings, backup, achievements, about, and widget previews.

import XCTest

final class StepsyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["STEPSY_UI_TEST_MODE"] = "1"
        app.launch()
        return app
    }

    func testHomeDashboardShowsSeededStepsAndOpensMenu() {
        let app = launchApp()
        let hero = app.staticTexts["hero_step_count"]
        XCTAssertTrue(hero.waitForExistence(timeout: 10))
        XCTAssertEqual(hero.label, "6240")

        let menuBtn = app.buttons["overflow_menu_button"]
        XCTAssertTrue(menuBtn.waitForExistence(timeout: 5))
        menuBtn.tap()
        XCTAssertTrue(app.buttons["Reports"].waitForExistence(timeout: 4) || app.buttons["menu_reports"].waitForExistence(timeout: 4))
    }

    func testEditStepCountIncreasesAndPersistsInHero() {
        let app = launchApp()
        let hero = app.staticTexts["hero_step_count"]
        XCTAssertTrue(hero.waitForExistence(timeout: 10))
        hero.tap()

        let field = app.textFields["number_input_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10)
        field.typeText(deleteString)
        field.typeText("7650")

        let okButton = app.buttons["OK"]
        XCTAssertTrue(okButton.waitForExistence(timeout: 3))
        okButton.tap()

        let updated = app.staticTexts["hero_step_count"]
        let expected = NSPredicate(format: "label == %@", "7650")
        expectation(for: expected, evaluatedWith: updated, handler: nil)
        waitForExpectations(timeout: 6)
    }

    func testPauseResumeAndTimedPauseSheet() {
        let app = launchApp()
        let fab = app.buttons["pause_resume_fab"]
        XCTAssertTrue(fab.waitForExistence(timeout: 10))
        fab.tap()

        // When paused, timed pause button becomes visible
        let timedBtn = app.buttons["pause_timed_fab"]
        XCTAssertTrue(timedBtn.waitForExistence(timeout: 5))
        timedBtn.tap()
        XCTAssertTrue(app.staticTexts["Pause step counting"].waitForExistence(timeout: 5))
        app.buttons["30 minutes"].tap()

        // Resume back to normal
        let resumeFab = app.buttons["pause_resume_fab"]
        XCTAssertTrue(resumeFab.waitForExistence(timeout: 5))
        resumeFab.tap()
        XCTAssertFalse(app.buttons["pause_timed_fab"].exists)
    }

    func testChartViewSwitchingAndCalendarMonthTap() {
        let app = launchApp()
        XCTAssertTrue(app.staticTexts["hero_step_count"].waitForExistence(timeout: 10))

        app.buttons["pill_monthly"].tap()
        app.buttons["pill_hourly"].tap()
        app.buttons["pill_daily"].tap()

        let chartToggle = app.buttons["chart_mode_toggle"]
        XCTAssertTrue(chartToggle.waitForExistence(timeout: 5))
        chartToggle.tap()
    }

    func testReportsScreenNavigationAndPeriodSwitch() {
        let app = launchApp()
        let menuBtn = app.buttons["overflow_menu_button"]
        XCTAssertTrue(menuBtn.waitForExistence(timeout: 10))
        menuBtn.tap()

        let reportsBtn = app.buttons["Reports"].exists ? app.buttons["Reports"] : app.buttons["menu_reports"]
        XCTAssertTrue(reportsBtn.waitForExistence(timeout: 5))
        reportsBtn.tap()

        XCTAssertTrue(app.staticTexts["Reports"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["pill_month"].waitForExistence(timeout: 5))
        app.buttons["pill_month"].tap()
        app.buttons["pill_year"].tap()
        app.buttons["pill_week"].tap()

        app.buttons["screen_back_button"].tap()
        XCTAssertTrue(app.buttons["overflow_menu_button"].waitForExistence(timeout: 5))
    }

    func testDailyGoalsScreenPresetsAndCustomGoal() {
        let app = launchApp()
        let menuBtn = app.buttons["overflow_menu_button"]
        XCTAssertTrue(menuBtn.waitForExistence(timeout: 10))
        menuBtn.tap()

        let goalsBtn = app.buttons["Daily Goal"].exists ? app.buttons["Daily Goal"] : app.buttons["menu_daily_goals"]
        XCTAssertTrue(goalsBtn.waitForExistence(timeout: 5))
        goalsBtn.tap()

        XCTAssertTrue(app.buttons["pill_7k"].waitForExistence(timeout: 6))
        app.buttons["pill_7k"].tap()
        XCTAssertTrue(app.buttons["pill_custom"].waitForExistence(timeout: 4))
        app.buttons["pill_custom"].tap()

        let field = app.textFields["number_input_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8)
        field.typeText(deleteString)
        field.typeText("8888")
        app.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["screen_back_button"].waitForExistence(timeout: 4))
        app.buttons["screen_back_button"].tap()
    }

    func testSettingsAndAboutScreens() {
        let app = launchApp()
        let menuBtn = app.buttons["overflow_menu_button"]
        XCTAssertTrue(menuBtn.waitForExistence(timeout: 10))
        menuBtn.tap()

        let settingsBtn = app.buttons["Settings"].exists ? app.buttons["Settings"] : app.buttons["menu_settings"]
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 5))
        settingsBtn.tap()

        XCTAssertTrue(app.buttons["settings_unit_row"].waitForExistence(timeout: 6))
        app.buttons["settings_unit_row"].tap()
        XCTAssertTrue(app.buttons["string_choice_imperial"].waitForExistence(timeout: 5))
        app.buttons["string_choice_metric"].tap()

        // Navigate to Backup from Settings
        XCTAssertTrue(app.buttons["settings_backup_row"].waitForExistence(timeout: 5))
        app.buttons["settings_backup_row"].tap()
        XCTAssertTrue(app.buttons["backup_import_row"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["backup_manual_row"].exists)
        XCTAssertTrue(app.buttons["backup_csv_row"].exists)
        app.buttons["screen_back_button"].tap()
        app.buttons["screen_back_button"].tap()

        // Open About
        XCTAssertTrue(app.buttons["overflow_menu_button"].waitForExistence(timeout: 5))
        app.buttons["overflow_menu_button"].tap()
        let aboutBtn = app.buttons["About"].exists ? app.buttons["About"] : app.buttons["menu_about"]
        XCTAssertTrue(aboutBtn.waitForExistence(timeout: 5))
        aboutBtn.tap()
        XCTAssertTrue(app.buttons["about_link_license"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Stepsy"].exists)
    }

    func testAchievementsAndWidgetGalleryScreens() {
        let app = launchApp()
        let trophy = app.buttons["open_achievements_button"]
        XCTAssertTrue(trophy.waitForExistence(timeout: 10))
        trophy.tap()

        XCTAssertTrue(app.staticTexts["Achievements"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["milestone_bell_button"].waitForExistence(timeout: 5))
        app.buttons["screen_back_button"].tap()

        XCTAssertTrue(app.buttons["overflow_menu_button"].waitForExistence(timeout: 5))
        app.buttons["overflow_menu_button"].tap()
        let widgetsBtn = app.buttons["Widgets Preview"].exists ? app.buttons["Widgets Preview"] : app.buttons["menu_widgets"]
        XCTAssertTrue(widgetsBtn.waitForExistence(timeout: 5))
        widgetsBtn.tap()
        XCTAssertTrue(app.staticTexts["Widgets Preview"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pill_plain"].waitForExistence(timeout: 4))
        app.buttons["pill_plain"].tap()
        app.buttons["pill_icon"].tap()
    }
}
