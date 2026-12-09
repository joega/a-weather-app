pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Changes.js" as Changes
import "Forecast.js" as Forecast

Popup {
    id: root
    objectName: "forecastChanges"
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(740, parent ? parent.width - 40 : 740)
    height: Math.min(720, parent ? parent.height - 40 : 720)
    padding: 24
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property var result: null
    property var hours: []
    property string state: "loading"
    property string units: "F"
    property string windUnits: "auto"
    property string place: ""
    signal retryRequested
    signal hoursRequested(var hour, string metric)
    onOpened: closeButton.forceActiveFocus()
    function revealFocus(item) {
        const flick = scroll.contentItem as Flickable;
        if (!flick || !flick.contentItem)
            return;
        if (item === closeButton) {
            flick.contentY = 0;
            return;
        }
        let ancestor = item;
        while (ancestor && ancestor !== body)
            ancestor = ancestor.parent;
        if (!ancestor)
            return;
        const point = item.mapToItem(flick.contentItem, 0, 0);
        if (point.y < flick.contentY || point.y + item.height > flick.contentY + flick.height) {
            const top = point.y < flick.contentY ? point.y : point.y + item.height - flick.height;
            flick.contentY = Math.max(0, Math.min(top, flick.contentHeight - flick.height));
        }
    }
    background: Rectangle {
        color: "#2c455a"
        radius: 18
        border.color: Tokens.border
    }
    Overlay.modal: Rectangle {
        color: "#990b1725"
    }
    contentItem: ScrollView {
        id: scroll
        objectName: "forecastChangesScroll"
        clip: true
        contentWidth: availableWidth
        contentHeight: body.implicitHeight
        rightPadding: 18
        ScrollBar.vertical.active: true
        Keys.onPressed: event => {
            const flick = scroll.contentItem as Flickable;
            if (!flick || [Qt.Key_Down, Qt.Key_Up, Qt.Key_PageDown, Qt.Key_PageUp, Qt.Key_Home, Qt.Key_End].indexOf(event.key) < 0)
                return;
            const limit = Math.max(0, flick.contentHeight - flick.height);
            const step = event.key === Qt.Key_Down ? 40 : event.key === Qt.Key_Up ? -40 : event.key === Qt.Key_PageDown ? flick.height * 0.8 : -flick.height * 0.8;
            flick.contentY = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? limit : Math.max(0, Math.min(limit, flick.contentY + step));
            event.accepted = true;
        }
        ScrollBar.vertical.policy: ScrollBar.AsNeeded
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            id: body
            width: scroll.availableWidth
            spacing: 16
            ActionButton {
                objectName: "retryForecastChanges"
                visible: root.state === "unavailable"
                text: I18n.t("Retry comparison")
                onClicked: root.retryRequested()
            }
            RowLayout {
                Layout.fillWidth: true
                PlainLabel {
                    Layout.fillWidth: true
                    text: I18n.t("Forecast changes")
                    font.pixelSize: Tokens.fontSize(26)
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                ActionButton {
                    id: closeButton
                    objectName: "closeForecastChanges"
                    iconName: "close"
                    accessibleLabel: I18n.t("Close forecast changes")
                    onClicked: root.close()
                }
            }
            PlainLabel {
                Layout.fillWidth: true
                text: I18n.t("%1 · Next 48 hours").arg(root.place)
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            PlainLabel {
                objectName: "forecastChangesStatus"
                visible: !root.result || root.result.changes.length === 0
                Layout.fillWidth: true
                text: I18n.observe(Changes.summary(root.result, root.state, root.units))
                font.pixelSize: Tokens.fontSize(18)
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            Repeater {
                model: root.result ? root.result.changes : []
                delegate: ColumnLayout {
                    id: changeRow
                    required property var modelData
                    required property int index
                    readonly property var chartTarget: Changes.chartTarget(modelData, root.hours)
                    Layout.fillWidth: true
                    spacing: 6
                    PlainLabel {
                        Layout.fillWidth: true
                        text: I18n.observe(Changes.title(changeRow.modelData, root.units))
                        font.pixelSize: Tokens.fontSize(19)
                        font.bold: true
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    PlainLabel {
                        Layout.fillWidth: true
                        text: I18n.observe(Forecast.timeRange(changeRow.modelData.start, changeRow.modelData.end, root.result.timezone, "long_offset", changeRow.modelData.range_label))
                        color: Tokens.secondary
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    PlainLabel {
                        Layout.fillWidth: true
                        text: I18n.observe(Changes.values(changeRow.modelData, root.units, root.windUnits, root.result.timezone))
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    ActionButton {
                        id: viewHours
                        objectName: "viewAffectedHours_" + changeRow.index
                        visible: changeRow.chartTarget !== null
                        text: I18n.t("View affected hours")
                        accessibleLabel: I18n.t("%1 · %2").arg(viewHours.text).arg(I18n.observe(Changes.title(changeRow.modelData, root.units)))
                        onClicked: {
                            viewHours.forceActiveFocus();
                            root.hoursRequested(changeRow.chartTarget.hour, changeRow.chartTarget.metric);
                        }
                    }
                }
            }
            PlainLabel {
                objectName: "forecastChangesCoverage"
                visible: root.result !== null && root.result.coverage.expected_points > 0
                Layout.fillWidth: true
                text: !root.result ? "" : I18n.t("Hours compared\nTemperature: %1/%2\nPrecipitation chance: %3/%4 · Amount: %5/%6 · Gusts: %7/%8\nMissing hours are excluded; partly elapsed precipitation and gust intervals are excluded.").arg(root.result.coverage.temperature).arg(root.result.coverage.expected_points).arg(root.result.coverage.probability).arg(root.result.coverage.expected_intervals).arg(root.result.coverage.precipitation).arg(root.result.coverage.expected_intervals).arg(root.result.coverage.gusts).arg(root.result.coverage.expected_intervals)
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            PlainLabel {
                objectName: "forecastChangesProvenance"
                visible: root.result !== null
                Layout.fillWidth: true
                text: !root.result ? "" : I18n.t("Open-Meteo · Forecasts retrieved\nCurrent: %1%2\n%3").arg(I18n.date(root.result.current_retrieved, root.result.timezone, "long_offset") || root.result.current_retrieved_label).arg((root.result.previous_retrieved ? I18n.t("\nPrevious viewed: ") + (I18n.date(root.result.previous_retrieved, root.result.timezone, "long_offset") || root.result.previous_retrieved_label) : I18n.t("\nNo previous viewed forecast is available."))).arg(root.result.timezone)
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            PlainLabel {
                visible: root.result !== null && (root.result.save_status === "unconfirmed" || root.result.history_recovered)
                Layout.fillWidth: true
                text: root.result && root.result.save_status === "unconfirmed" ? I18n.t("History could not be saved. This comparison is available for this session; it may be lost after restarting.") : I18n.t("Earlier saved history was unavailable. A new comparison history has started.")
                color: "#ffd99b"
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            PlainLabel {
                Layout.fillWidth: true
                text: I18n.t("Highlights show larger revisions in matching forecast hours. Smaller changes may still matter. Precipitation windows describe modeled hours, not exact onset times. Retrieval times are when this app obtained the data. These comparisons do not measure forecast accuracy.")
                font.pixelSize: Tokens.fontSize(12)
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }
}
