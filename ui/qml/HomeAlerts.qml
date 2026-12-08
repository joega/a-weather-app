pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Forecast.js" as Forecast

Popup {
    id: root
    objectName: "homeAlertsPopup"
    property var feed: null
    readonly property var alerts: feed ? feed.alerts : null
    property double now: Date.now()
    readonly property var activeItems: alerts ? alerts.items.filter(item => Date.parse(item.expires) > now) : []
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(660, parent ? parent.width - 40 : 660)
    height: Math.min(560, parent ? parent.height - 40 : 560)
    padding: 16
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: closeButton.forceActiveFocus()

    Timer {
        interval: 1000
        running: root.visible && root.activeItems.length > 0
        repeat: true
        onTriggered: root.now = Date.now()
    }
    background: Rectangle {
        color: "#2c455a"
        radius: 18
        border.color: Tokens.border
    }
    Overlay.modal: Rectangle {
        color: "#990b1725"
    }
    contentItem: ColumnLayout {
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            PlainLabel {
                Layout.fillWidth: true
                text: I18n.t("View Home alerts")
                font.pixelSize: Tokens.fontSize(23)
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            ActionButton {
                id: closeButton
                iconName: "close"
                accessibleLabel: I18n.t("Close")
                onClicked: root.close()
            }
        }
        PlainLabel {
            objectName: "homeAlertsPlace"
            Layout.fillWidth: true
            text: root.feed ? root.feed.place : ""
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }
        PlainLabel {
            Layout.fillWidth: true
            visible: text !== ""
            text: {
                if (!root.alerts || root.alerts.status === "unavailable")
                    return I18n.t("Alert status unavailable");
                if (root.alerts.status === "not_supported_here")
                    return I18n.t("Official alerts are not supported here");
                if (root.alerts.freshness === "stale")
                    return I18n.t("Cached alert feed · current alert status unavailable");
                if (root.alerts.items.length === 0)
                    return I18n.t("No active NWS alerts reported");
                return root.activeItems.length === 0 ? I18n.t("Alert status unavailable") : "";
            }
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            color: Tokens.secondary
        }
        PlainLabel {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.alerts && root.alerts.fetched_at ? I18n.t("As of ") + I18n.observe(Forecast.localTime(root.alerts.fetched_at, root.feed.timezone, "saved_weather_time")) : ""
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            color: Tokens.secondary
        }
        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            AlertsPanel {
                objectName: "homeAlertsList"
                width: scroll.availableWidth
                visible: alerts.length > 0
                alerts: root.activeItems
                source: root.alerts ? root.alerts.source ?? "" : ""
                timezone: root.feed ? root.feed.timezone : "UTC"
            }
        }
    }
}
