import QtQuick
import QtTest

// Interaction tests for SettingsDialog.qml: the things the plain `qml` harness
// in dialog.qml cannot reach, because they need real key and mouse events
// delivered to a shown window.
//
//   * Esc dismissal, including the two-stage case with a dropdown open
//   * click-outside dismissal, and NOT dismissing on a click on the panel
//   * Tab between rows and arrow keys on the focused control
//
// Run by tests/run.sh under qmltestrunner with QT_QPA_PLATFORM=offscreen and
// the software renderer, so there is still no compositor involved and nothing
// is drawn on the real desktop. What remains untestable here is only the
// layer-shell surface itself (WlrLayershell.*), which run.sh strips.
//
// Controls are located by their option values and slider ranges rather than by
// index, so inserting a row does not silently retarget an assertion.
Item {
    id: stage

    width: 900
    height: 760

    property int editRequests: 0

    readonly property string baseConfig: JSON.stringify({
        geometry: {
            anchor: "top-left",
            margins: { top: 24, left: 24, right: 24, bottom: 24 },
            columns: 0,
            screen: ""
        },
        behaviour: { icon_size: "medium", activate: "double", label_position: "below" },
        items: []
    })

    // What the dialog's scrim darkens on a real desktop.
    Rectangle {
        anchors.fill: parent
        color: "#4a4a57"
    }

    Dialog {
        id: dlg
        anchors.fill: parent
        onEditRequested: stage.editRequests++
    }

    function walk(o, out) {
        const kids = o.children || [];
        for (let i = 0; i < kids.length; i++) { out.push(kids[i]); walk(kids[i], out); }
        return out;
    }

    // --- locating controls by what they are, not where they are -------------

    function sliderInRange(from, to) {
        return only(walk(dlg, []).filter(o => o.commit !== undefined && o.heldValue !== undefined
            && o.from === from && o.to === to), "slider " + from + ".." + to);
    }

    function segmentedWith(value) {
        return only(walk(dlg, []).filter(o => o.options !== undefined && o.expanded === undefined
            && o.options.some(x => x.value === value)), "segmented offering " + value);
    }

    function dropdown() {
        return only(walk(dlg, []).filter(o => o.options !== undefined && o.expanded !== undefined),
            "dropdown");
    }

    function pushButton(quiet) {
        return only(walk(dlg, []).filter(o => o.quiet === quiet && o.label !== undefined
            && o.options === undefined), "push button quiet=" + quiet);
    }

    function only(list, what) {
        if (list.length !== 1)
            throw new Error("expected exactly one " + what + ", found " + list.length);
        return list[0];
    }

    // Every control that takes Tab focus.
    function focusable() {
        return walk(dlg, []).filter(o => o.activeFocusOnTab === true);
    }

    function focusItem() {
        return stage.Window.activeFocusItem;
    }

    TestCase {
        id: tc

        name: "SettingsDialogInteraction"
        when: windowShown

        // The dialog is reopened from scratch for every test, and the config is
        // put back to the example values, so no test can lean on another's state.
        function init() {
            Config.externalEdit(stage.baseConfig);
            dlg.close();
            dlg.show();
            stage.editRequests = 0;
            verify(dlg.open, "the dialog should be open at the start of each test");
        }

        function cleanup() {
            dlg.close();
        }

        // `keys` is a FocusScope and remembers its last focused child, so the
        // number of Tabs needed is not fixed. Tab until the wanted control has
        // focus instead of counting.
        function tabTo(control) {
            const stops = stage.focusable().length;
            for (let i = 0; i <= stops; i++) {
                if (stage.focusItem() === control) return;
                keyClick(Qt.Key_Tab);
            }
            fail("Tab never reached " + control + " in " + stops + " stops");
        }

        // --- Esc ------------------------------------------------------------

        function test_escape_closes() {
            keyClick(Qt.Key_Escape);
            verify(!dlg.open, "Esc should close the dialog");
        }

        function test_escape_closes_from_a_focused_control() {
            const corner = stage.segmentedWith("top-left");
            tabTo(corner);
            compare(stage.focusItem(), corner, "the corner control should have focus");
            keyClick(Qt.Key_Escape);
            verify(!dlg.open, "Esc should close the dialog from a focused control too");
        }

        // The Monitor dropdown swallows the first Esc to shut itself, and lets
        // the second one through to the dialog.
        function test_escape_shuts_an_open_dropdown_before_the_dialog() {
            const dd = stage.dropdown();
            tabTo(dd);
            keyClick(Qt.Key_Return);
            verify(dd.expanded, "Return should expand the dropdown");

            keyClick(Qt.Key_Escape);
            verify(!dd.expanded, "the first Esc should shut the dropdown");
            verify(dlg.open, "the first Esc should NOT close the dialog");

            keyClick(Qt.Key_Escape);
            verify(!dlg.open, "the second Esc should close the dialog");
        }

        // --- click away -----------------------------------------------------

        // The panel is 520 wide and centred in a 900-wide stage, so it spans
        // x 190..710 and x=20 is backdrop whatever the panel's height is.
        function test_click_outside_closes() {
            mouseClick(stage, 20, stage.height / 2);
            verify(!dlg.open, "a click on the backdrop should close the dialog");
        }

        function test_click_on_the_panel_keeps_it_open() {
            // Just inside the panel's left edge, in its 16px padding, so this
            // lands on the panel itself rather than on any control.
            mouseClick(stage, 196, stage.height / 2);
            verify(dlg.open, "a click on the panel should not close the dialog");
        }

        function test_click_outside_does_not_write_the_config() {
            const before = Config.writes;
            mouseClick(stage, 20, stage.height / 2);
            verify(!dlg.open, "the dialog should have closed");
            compare(Config.writes, before, "dismissing should not save anything");
        }

        // --- Tab ------------------------------------------------------------

        function test_tab_reaches_every_control_and_cycles() {
            const stops = stage.focusable().length;
            verify(stops >= 8, "expected at least 8 focusable rows, found " + stops);

            // Land on a known first stop, wherever focus happens to be now.
            const first = stage.segmentedWith("top-left");
            tabTo(first);

            const seen = [first];
            for (let i = 1; i < stops; i++) {
                keyClick(Qt.Key_Tab);
                const f = stage.focusItem();
                verify(seen.indexOf(f) === -1, "Tab revisited " + f + " after " + i + " stops");
                verify(stage.focusable().indexOf(f) !== -1,
                    "Tab left the dialog's controls and landed on " + f);
                seen.push(f);
            }
            compare(seen.length, stops, "Tab should visit every focusable row once");

            keyClick(Qt.Key_Tab);
            compare(stage.focusItem(), first, "Tab should wrap back to the first row");
        }

        function test_tab_does_not_close_the_dialog() {
            for (let i = 0; i < stage.focusable().length + 2; i++) keyClick(Qt.Key_Tab);
            verify(dlg.open, "tabbing around should leave the dialog open");
        }

        function test_closing_releases_keyboard_focus() {
            tabTo(stage.segmentedWith("top-left"));
            keyClick(Qt.Key_Escape);
            verify(!dlg.open, "the dialog should have closed");
            verify(stage.focusable().indexOf(stage.focusItem()) === -1,
                "no control inside a closed dialog should hold focus, got " + stage.focusItem());
        }

        // --- arrow keys on the focused control ------------------------------

        function test_arrows_move_a_segmented_control() {
            const corner = stage.segmentedWith("top-left");
            tabTo(corner);
            compare(Config.geometry.anchor, "top-left");

            keyClick(Qt.Key_Right);
            compare(Config.geometry.anchor, "top-right", "Right should pick the next corner");

            keyClick(Qt.Key_Left);
            compare(Config.geometry.anchor, "top-left", "Left should pick the previous corner");

            // Wrapping backwards off the start lands on the last option.
            keyClick(Qt.Key_Left);
            compare(Config.geometry.anchor, "bottom-right", "Left should wrap to the last corner");

            // Up/Down are wired to the same steps as Left/Right.
            keyClick(Qt.Key_Down);
            compare(Config.geometry.anchor, "top-left", "Down should wrap forwards");
            keyClick(Qt.Key_Up);
            compare(Config.geometry.anchor, "bottom-right", "Up should step backwards");
        }

        function test_arrows_nudge_the_edge_spacing_slider() {
            const spacing = stage.sliderInRange(0, 120);
            tabTo(spacing);
            compare(Config.geometry.margins.top, 24);

            keyClick(Qt.Key_Right);
            compare(Config.geometry.margins.top, 25, "Right should add one pixel");
            compare(Config.geometry.margins.left, 25, "all four sides should move together");
            compare(Config.geometry.margins.right, 25);
            compare(Config.geometry.margins.bottom, 25);

            keyClick(Qt.Key_Left);
            keyClick(Qt.Key_Left);
            compare(Config.geometry.margins.top, 23, "Left should take one pixel off");
        }

        // One keypress is one save: the debounce timer must not turn an arrow
        // key into a second write later on.
        function test_one_arrow_key_is_one_save() {
            const spacing = stage.sliderInRange(0, 120);
            tabTo(spacing);

            const before = Config.writes;
            keyClick(Qt.Key_Right);
            compare(Config.writes, before + 1, "one arrow key should save exactly once");

            wait(400);  // longer than the slider's trailing timer
            compare(Config.writes, before + 1, "the debounce timer should not add a write");
        }

        function test_arrows_clamp_at_the_slider_ends() {
            const columns = stage.sliderInRange(0, 12);
            tabTo(columns);
            compare(Config.geometry.columns, 0, "the example config is on Auto");

            keyClick(Qt.Key_Left);
            compare(Config.geometry.columns, 0, "Left at the bottom end should stay put");

            for (let i = 0; i < 14; i++) keyClick(Qt.Key_Right);
            compare(Config.geometry.columns, 12, "Right should stop at the top of the range");
        }

        function test_arrows_move_the_monitor_dropdown() {
            const dd = stage.dropdown();
            tabTo(dd);
            compare(Config.geometry.screen, "", "Automatic to begin with");

            keyClick(Qt.Key_Down);
            compare(Config.geometry.screen, "DP-1", "Down should pick the first real output");
            keyClick(Qt.Key_Up);
            compare(Config.geometry.screen, "", "Up should go back to Automatic");
        }

        // --- footer buttons by keyboard -------------------------------------

        function test_done_closes_on_return_and_space() {
            const done = stage.pushButton(false);
            tabTo(done);
            keyClick(Qt.Key_Return);
            verify(!dlg.open, "Return on Done should close the dialog");

            dlg.show();
            tabTo(stage.pushButton(false));
            keyClick(Qt.Key_Space);
            verify(!dlg.open, "Space on Done should close the dialog");
        }

        function test_edit_config_file_closes_and_asks_for_the_editor() {
            const edit = stage.pushButton(true);
            tabTo(edit);
            compare(stage.editRequests, 0);

            keyClick(Qt.Key_Return);
            compare(stage.editRequests, 1, "the footer button should ask for the editor");
            verify(!dlg.open, "and should close the dialog behind it");
        }
    }
}
