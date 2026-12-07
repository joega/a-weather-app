pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Forecast.js" as Forecast

GlassPanel {
    id: root
    property var days: []
    property string timezone: "UTC"
    property string units: "F"
    property bool compact: false
    readonly property real columnSpacing: 8 * Tokens.textScale
    readonly property real dateColumnWidth: {
        // Read the font property so measurements also follow font resolution
        // and text-size changes, rather than only changes to the day strings.
        const padding = rowFont.font.pixelSize / 8;
        let width = 0;
        for (let day of days.slice(0, 10))
            width = Math.max(width, rowFont.advanceWidth(dayText(day)));
        return Math.ceil(width + padding);
    }
    readonly property real temperatureColumnWidth: {
        const padding = rowFont.font.pixelSize / 8;
        let width = 0;
        for (let day of days.slice(0, 10))
            for (let value of [day.low_c, day.high_c])
                width = Math.max(width, rowFont.advanceWidth(I18n.observe(Forecast.temp(value, units))));
        return Math.ceil(width + padding);
    }
    // Reserve readable dates, icons and numeric temperatures first. Conditions
    // may elide or disappear; the graph takes all remaining horizontal space.
    readonly property real conditionColumnWidth: {
        const remaining = Math.max(0, width - 56 - dateColumnWidth - 34 - 2 * temperatureColumnWidth - 4 * columnSpacing);
        return remaining >= 160 * Tokens.textScale ? Math.min(160 * Tokens.textScale, (remaining - columnSpacing) * 0.4) : 0;
    }
    function dayText(day) {
        return I18n.date(day.date, root.timezone, "forecast_day") || day.day_label;
    }
    FontMetrics {
        id: rowFont
        font.family: I18n.fontFamily
        font.pixelSize: Tokens.fontSize(15)
    }
    readonly property int rowHeight: Math.ceil((compact ? 33 : 37) * Tokens.textScale)
    signal daySelected(var day)
    property real rangeLow: {
        let n = 100;
        for (let d of days)
            if (d.low_c !== null)
                n = Math.min(n, d.low_c);
        return n;
    }
    property real rangeHigh: {
        let n = -150;
        for (let d of days)
            if (d.high_c !== null)
                n = Math.max(n, d.high_c);
        return n;
    }
    implicitHeight: root.days.length === 0 ? 124 * Tokens.textScale : 66 * Tokens.textScale + Math.min(10, days.length) * root.rowHeight
    PlainLabel {
        x: 20
        y: 14
        text: I18n.t("10-day forecast")
        font.pixelSize: Tokens.fontSize(20)
        font.weight: Font.DemiBold
    }
    PlainLabel {
        visible: root.days.length === 0
        x: 20
        y: 64
        text: I18n.t("Daily forecast unavailable")
        color: Tokens.secondary
    }
    Column {
        visible: root.days.length > 0
        x: 20
        y: 50 * Tokens.textScale
        width: parent.width - 40
        Repeater {
            model: root.days.slice(0, 10)
            delegate: Button {
                id: dayRow
                required property var modelData
                required property int index
                objectName: "forecastDay_" + index
                width: parent.width
                height: root.rowHeight
                leftPadding: 8
                rightPadding: 8
                topPadding: 3
                bottomPadding: 3
                Accessible.name: I18n.t("%1, %2, low %3, high %4. Open details").arg((I18n.date(modelData.date, root.timezone, "forecast_date") || modelData.day_label)).arg(I18n.observe(Forecast.title(modelData.condition))).arg(I18n.observe(Forecast.temp(modelData.low_c, root.units))).arg(I18n.observe(Forecast.temp(modelData.high_c, root.units)))
                onClicked: root.daySelected(modelData)
                background: Rectangle {
                    radius: 7
                    color: dayRow.hovered || dayRow.activeFocus ? "#305e819a" : "transparent"
                    border.color: dayRow.activeFocus ? Tokens.accent : "transparent"
                }
                contentItem: RowLayout {
                    spacing: root.columnSpacing
                    PlainLabel {
                        objectName: "forecastDayDate_" + dayRow.index
                        Layout.minimumWidth: root.dateColumnWidth
                        Layout.maximumWidth: root.dateColumnWidth
                        text: root.dayText(dayRow.modelData)
                        font.pixelSize: Tokens.fontSize(15)
                        elide: Text.ElideNone
                    }
                    WeatherIcon {
                        Layout.minimumWidth: 34
                        Layout.maximumWidth: 34
                        Layout.preferredHeight: 31
                        condition: dayRow.modelData.condition
                    }
                    PlainLabel {
                        Layout.minimumWidth: root.conditionColumnWidth
                        Layout.maximumWidth: root.conditionColumnWidth
                        visible: root.conditionColumnWidth > 0
                        text: I18n.observe(Forecast.title(dayRow.modelData.condition))
                        font.pixelSize: Tokens.fontSize(13)
                        color: Tokens.secondary
                    }
                    PlainLabel {
                        objectName: "forecastDayLow_" + dayRow.index
                        Layout.minimumWidth: root.temperatureColumnWidth
                        Layout.maximumWidth: root.temperatureColumnWidth
                        horizontalAlignment: Text.AlignRight
                        text: I18n.observe(Forecast.temp(dayRow.modelData.low_c, root.units))
                        font.pixelSize: Tokens.fontSize(15)
                    }
                    Rectangle {
                        objectName: "forecastDayTrack_" + dayRow.index
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 0
                        Layout.preferredHeight: 5
                        radius: 3
                        color: "#507d94a9"
                        Rectangle {
                            objectName: "forecastDayRange_" + dayRow.index
                            visible: dayRow.modelData.low_c !== null && dayRow.modelData.high_c !== null
                            x: Math.max(0, Math.min(parent.width - width, (dayRow.modelData.low_c - root.rangeLow) / Math.max(1, root.rangeHigh - root.rangeLow) * parent.width))
                            width: Math.min(parent.width, Math.max(3, (dayRow.modelData.high_c - dayRow.modelData.low_c) / Math.max(1, root.rangeHigh - root.rangeLow) * parent.width))
                            height: 5
                            radius: 3
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0
                                    color: "#77c4f3"
                                }
                                GradientStop {
                                    position: 1
                                    color: Tokens.gold
                                }
                            }
                        }
                    }
                    PlainLabel {
                        objectName: "forecastDayHigh_" + dayRow.index
                        Layout.minimumWidth: root.temperatureColumnWidth
                        Layout.maximumWidth: root.temperatureColumnWidth
                        horizontalAlignment: Text.AlignRight
                        text: I18n.observe(Forecast.temp(dayRow.modelData.high_c, root.units))
                        font.pixelSize: Tokens.fontSize(15)
                    }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Tokens.border
                    opacity: 0.45
                }
            }
        }
    }
}
