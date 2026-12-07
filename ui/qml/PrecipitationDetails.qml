pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Forecast.js" as Forecast
import "Precipitation.js" as Precipitation

Popup {
    id: root
    objectName: "precipitationDetails"
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(760, parent ? parent.width - 40 : 760)
    height: Math.min(770, parent ? parent.height - 40 : 770)
    padding: 24
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property var result: null
    property string state: "loading"
    property string error: ""
    property string place: ""
    property string units: "F"
    property int selectedIndex: 0
    readonly property var day: result ? result.days.find(d => d.date === result.date) || null : null
    readonly property var chartHours: result ? I18n.observe(Precipitation.chartHours(result.hours)) : []
    readonly property var hour: result && selectedIndex < chartHours.length ? result.hours.find(h => Date.parse(h.start) === Date.parse(chartHours[selectedIndex].time)) || null : null
    signal requested(string date)
    function revealFocus(item) {
        const flick = scroll.contentItem as Flickable;
        if (!flick || !item)
            return;
        let ancestor = item;
        while (ancestor && ancestor !== flick.contentItem)
            ancestor = ancestor.parent;
        if (!ancestor)
            return;
        const y = item.mapToItem(flick.contentItem, 0, 0).y;
        if (y < flick.contentY + 12)
            flick.contentY = Math.max(0, y - 12);
        else if (y + item.height > flick.contentY + flick.height - 12)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y + item.height - flick.height + 12));
    }
    onOpened: closeButton.forceActiveFocus()
    onResultChanged: selectedIndex = 0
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
        objectName: "precipitationScroll"
        clip: true
        contentWidth: availableWidth
        contentHeight: body.implicitHeight
        rightPadding: 18
        ScrollBar.vertical.active: true
        ScrollBar.vertical.policy: ScrollBar.AsNeeded
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        Keys.onPressed: event => {
            const flick = scroll.contentItem as Flickable;
            if (!flick || [Qt.Key_PageDown, Qt.Key_PageUp].indexOf(event.key) < 0)
                return;
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + (event.key === Qt.Key_PageDown ? 1 : -1) * flick.height * .8));
            event.accepted = true;
        }
        ColumnLayout {
            id: body
            width: scroll.availableWidth
            spacing: 16
            RowLayout {
                Layout.fillWidth: true
                PlainLabel {
                    Layout.fillWidth: true
                    text: I18n.t("Rain & snow totals")
                    font.pixelSize: Tokens.fontSize(26)
                }
                ActionButton {
                    id: closeButton
                    objectName: "closePrecipitation"
                    iconName: "close"
                    accessibleLabel: I18n.t("Close rain and snow")
                    onClicked: root.close()
                }
            }
            PlainLabel {
                Layout.fillWidth: true
                text: I18n.t("Forecast rainfall and snowfall amounts for each day.")
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                font.pixelSize: Tokens.fontSize(14)
            }
            PlainLabel {
                Layout.fillWidth: true
                text: root.place + (root.result ? " · " + root.result.timezone : "")
                color: Tokens.secondary
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            RowLayout {
                Layout.fillWidth: true
                SettingsComboBox {
                    objectName: "precipitationDate"
                    Layout.fillWidth: true
                    Accessible.name: I18n.t("Rain and snow forecast date")
                    model: root.result ? root.result.days.map(day => ({
                                date: day.date,
                                label: I18n.date(day.date, root.result.timezone, "forecast_date") || day.label
                            })) : []
                    textRole: "label"
                    valueRole: "date"
                    currentIndex: root.result ? root.result.days.findIndex(d => d.date === root.result.date) : -1
                    enabled: count > 0
                    onActivated: root.requested(currentValue)
                }
                ActionButton {
                    objectName: "precipitationToday"
                    text: I18n.t("Today")
                    onClicked: root.requested("")
                }
            }
            PlainLabel {
                objectName: "precipitationStatus"
                Layout.fillWidth: true
                text: root.error === "precipitation_location_required" ? I18n.t("Choose a location using the pin beside the city name, then open its rain and snow totals.") : root.error === "precipitation_service_unavailable" ? I18n.t("The weather service is disconnected. Reopen the app to reconnect.") : root.error === "precipitation_forecast_loading" ? I18n.t("The forecast is still loading. Try again in a moment.") : root.error === "precipitation_location_busy" ? I18n.t("The location is still loading. Try again when it is ready.") : root.error === "precipitation_in_use" ? I18n.t("Rain and snow details are open in another window.") : root.error === "precipitation_context_changed" ? I18n.t("The place changed. Open its rain and snow details again.") : root.state === "loading" ? I18n.t("Loading rain and snow…") : root.state === "waiting" ? I18n.t("Waiting before the next update…") : root.result && root.result.fetched_at ? (root.state === "stale" ? I18n.t("Cached forecast · ") : I18n.t("Updated ")) + (I18n.date(root.result.fetched_at, root.result.timezone, "long") || root.result.fetched_label) + (root.result.refreshing ? I18n.t(" · Refreshing…") : root.result.error === "fetch_failed" ? I18n.t(" · Refresh unavailable; retrying while open") : root.result.error === "offline" ? I18n.t(" · Offline") : "") : root.result && root.result.error === "offline" ? I18n.t("No rain and snow details are saved for this place.") : I18n.t("Rain and snow details are unavailable.")
                color: Tokens.secondary
                font.pixelSize: Tokens.fontSize(13)
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            ActionButton {
                objectName: "retryPrecipitation"
                visible: root.state === "unavailable" && root.error !== "precipitation_location_required" && root.error !== "precipitation_service_unavailable"
                text: I18n.t("Try again")
                onClicked: root.requested(root.result ? root.result.date : "")
            }
            ColumnLayout {
                visible: root.day !== null
                Layout.fillWidth: true
                spacing: 16
                PlainLabel {
                    Layout.fillWidth: true
                    text: root.day ? I18n.observe(Precipitation.indicated(root.day.kind)) : ""
                    font.pixelSize: Tokens.fontSize(20)
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: width < 500 ? 1 : 3
                    columnSpacing: 16
                    rowSpacing: 12
                    Repeater {
                        model: [
                            {
                                key: "total_mm",
                                title: I18n.t("Liquid equivalent")
                            },
                            {
                                key: "rain_mm",
                                title: I18n.t("Rain & showers")
                            },
                            {
                                key: "snow_cm",
                                title: I18n.t("New snowfall")
                            }
                        ]
                        delegate: ColumnLayout {
                            id: amount
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 6
                            PlainLabel {
                                Layout.fillWidth: true
                                text: amount.modelData.title
                                color: Tokens.secondary
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                            }
                            PlainLabel {
                                objectName: "precipitationDaily_" + amount.modelData.key
                                Layout.fillWidth: true
                                text: I18n.observe(Precipitation.accumulation(root.day, amount.modelData.key, root.units))
                                font.pixelSize: Tokens.fontSize(26)
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                            }
                            PlainLabel {
                                Layout.fillWidth: true
                                text: I18n.observe(Precipitation.coverage(root.day, amount.modelData.key))
                                color: Tokens.secondary
                                font.pixelSize: Tokens.fontSize(12)
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                            }
                        }
                    }
                }
                PlainLabel {
                    Layout.fillWidth: true
                    text: I18n.t("Modeled totals for the whole local day, including earlier hours. Liquid equivalent includes snow and other precipitation expressed as water.")
                    color: Tokens.secondary
                    font.pixelSize: Tokens.fontSize(13)
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                PlainLabel {
                    objectName: "precipitationWetHours"
                    Layout.fillWidth: true
                    text: !root.day ? "" : I18n.t("Highest available hourly chance: %1\n%2. This is not continuous rain or snow duration.").arg(I18n.observe(Forecast.percent(root.day.chance_max))).arg((root.day.wet_hours_subtotal === null ? I18n.t("Modeled wet hours unavailable") : I18n.t("%n modeled hour(s) with at least 0.1 mm", root.day.wet_hours_subtotal) + (root.units === "F" ? I18n.t(" (0.004 in)") : "") + (root.day.wet_hours === null ? I18n.t(" · Partial coverage") : "")))
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                PlainLabel {
                    text: I18n.t("Hourly liquid equivalent")
                    font.pixelSize: Tokens.fontSize(18)
                }
                ForecastChart {
                    timezone: root.result ? root.result.timezone : "UTC"
                    objectName: "precipitationTrend"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 180
                    hours: root.chartHours
                    units: root.units
                    metric: "precipitation_rate_mm_hr"
                    metricLabel: I18n.t("Hourly liquid-equivalent precipitation")
                    selectedIndex: root.selectedIndex
                    onSelected: index => root.selectedIndex = index
                }
                RowLayout {
                    Layout.fillWidth: true
                    ActionButton {
                        objectName: "precipitationPreviousHour"
                        text: I18n.t("Previous")
                        enabled: root.selectedIndex > 0
                        onClicked: root.selectedIndex--
                    }
                    PlainLabel {
                        objectName: "precipitationInterval"
                        Layout.fillWidth: true
                        text: root.hour ? (I18n.date(root.hour.end, root.result.timezone, "long") || root.hour.label) : I18n.t("Hourly data unavailable")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    ActionButton {
                        objectName: "precipitationNextHour"
                        text: I18n.t("Next")
                        enabled: root.selectedIndex < root.chartHours.length - 1
                        onClicked: root.selectedIndex++
                    }
                }
                PlainLabel {
                    objectName: "precipitationHourAmounts"
                    Layout.fillWidth: true
                    text: root.hour ? I18n.t("Liquid %1 · Rain %2 · New snow %3\nChance %4 · %5").arg(I18n.observe(Precipitation.liquid(root.hour.total_mm, root.units))).arg(I18n.observe(Precipitation.liquid(root.hour.rain_mm, root.units))).arg(I18n.observe(Precipitation.snow(root.hour.snow_cm, root.units))).arg(I18n.observe(Forecast.percent(root.hour.chance))).arg(I18n.observe(Precipitation.indicated(root.hour.kind))) : I18n.t("No amount is available for this interval.")
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                PlainLabel {
                    Layout.fillWidth: true
                    text: root.hour ? I18n.t("At the interval's end: ground snow %1 · Freezing level %2 above sea level.").arg(I18n.observe(Precipitation.snow(root.hour.depth_m === null ? null : root.hour.depth_m * 100, root.units))).arg(I18n.observe(Precipitation.height(root.hour.freezing_m, root.units))) : ""
                    color: Tokens.secondary
                    font.pixelSize: Tokens.fontSize(13)
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                PlainLabel {
                    objectName: "precipitationSnowDepth"
                    Layout.fillWidth: true
                    text: I18n.t("Snow on the ground: %1\nFreezing level: %2 above sea level").arg(I18n.observe(Precipitation.range(root.day, "depth", root.units))).arg(I18n.observe(Precipitation.range(root.day, "freezing", root.units)))
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                PlainLabel {
                    Layout.fillWidth: true
                    text: I18n.t("Ground snow and freezing level show the range of available samples. Ground snow is not new snowfall. These values do not predict pavement icing or travel safety.%1").arg((root.day && root.day.boundary_hours ? I18n.t(" Some hourly intervals cross a local-day boundary and are excluded from totals.") : ""))
                    color: Tokens.secondary
                    font.pixelSize: Tokens.fontSize(13)
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
            }
            PlainLabel {
                objectName: "precipitationSource"
                Layout.fillWidth: true
                text: I18n.t("Source: Open-Meteo best match · Modeled forecast%1").arg((root.result && root.result.save_failed ? I18n.t("\nThese details could not be saved for offline use.") : ""))
                color: Tokens.secondary
                font.pixelSize: Tokens.fontSize(12)
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }
}
