pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Dashboard.js" as Dashboard

ColumnLayout {
    id: root
    property var preferences: I18n.observe(Dashboard.defaults())
    property bool paired: false
    property bool panelsActive: true
    required property real viewportTop
    required property real viewportHeight
    property var components: ({})
    property var mapItem: null
    property Item mapSlot: null
    property var rows: []
    readonly property string rowKey: JSON.stringify(I18n.observe(Dashboard.rows(preferences.sections, true)))
    onRowKeyChanged: rows = JSON.parse(rowKey)
    property bool layoutReady: false
    function prepareLayout() {
        // Layout items begin at y=0 until polished. Wait for their real
        // positions before deciding which cards are on the first screen.
        parent.ensurePolished();
        ensurePolished();
        for (let i = 0; i < dashboardRows.count; i++)
            dashboardRows.itemAt(i).ensurePolished();
        layoutReady = true;
    }
    onRowsChanged: {
        layoutReady = false;
        Qt.callLater(prepareLayout);
    }
    Component.onCompleted: Qt.callLater(prepareLayout)
    readonly property real mapTop: {
        let item = mapSlot, top = 0;
        // Reading each ancestor's y keeps this binding current after resize,
        // section reordering and changes to a preceding card's height.
        while (item && item !== root) {
            top += item.y;
            item = item.parent;
        }
        return top;
    }
    spacing: preferences.density === "compact" ? 10 : 16
    Repeater {
        id: dashboardRows
        model: root.rows
        delegate: GridLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            columns: root.paired ? row.modelData.length : 1
            columnSpacing: root.spacing
            rowSpacing: root.spacing
            Repeater {
                model: row.modelData
                delegate: Item {
                    id: slot
                    required property string modelData
                    objectName: "dashboardSlot_" + modelData
                    readonly property real heightHint: ({
                            hourly: 220,
                            daily: 436,
                            metrics: 420,
                            maps: 700,
                            air_quality: 280
                        })[modelData] * Tokens.textScale
                    implicitHeight: section.item ? (section.item as Item).implicitHeight : heightHint
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.paired && row.modelData.length === 2 ? (modelData === "daily" ? 54 : 44) : 1
                    Component.onCompleted: if (modelData === "maps")
                        root.mapSlot = slot
                    Component.onDestruction: if (root.mapSlot === slot)
                        root.mapSlot = null
                    Loader {
                        id: section
                        objectName: "dashboardSection_" + slot.modelData
                        anchors.fill: parent
                        property bool reached: false
                        readonly property bool inReach: root.layoutReady && root.panelsActive && row.y + slot.y < root.viewportTop + root.viewportHeight
                        function loadIfReached() {
                            if (inReach)
                                reached = true;
                        }
                        onInReachChanged: if (inReach && !reached)
                            Qt.callLater(loadIfReached)
                        // Preserve the map layer once visited. The map's
                        // inactive path already stops playback and requests.
                        active: reached
                        sourceComponent: root.components[slot.modelData] || null
                        onItemChanged: if (slot.modelData === "maps")
                            root.mapItem = item
                        Component.onDestruction: if (slot.modelData === "maps" && root.mapItem === item)
                            root.mapItem = null
                        Connections {
                            target: root
                            function onPanelsActiveChanged() {
                                if (!root.panelsActive && slot.modelData !== "maps")
                                    section.reached = false;
                            }
                        }
                    }
                    // Keep uninstantiated cards in the tab order. When the
                    // slot gets focus, replace it with the real controls.
                    Control {
                        id: tabTarget
                        objectName: "dashboardDeferred_" + slot.modelData
                        anchors.fill: parent
                        visible: !section.active && root.panelsActive
                        focusPolicy: Qt.TabFocus
                        Accessible.role: Accessible.Pane
                        Accessible.name: I18n.observe(Dashboard.title(slot.modelData))
                        onActiveFocusChanged: if (activeFocus && !section.active) {
                            const backward = focusReason === Qt.BacktabFocusReason;
                            section.reached = true;
                            const next = backward ? nextItemInFocusChain(false) : section.nextItemInFocusChain(true);
                            if (next)
                                next.forceActiveFocus(backward ? Qt.BacktabFocusReason : Qt.TabFocusReason);
                        }
                    }
                }
            }
        }
    }
}
