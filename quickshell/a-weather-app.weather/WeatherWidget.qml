import "Translations.js" as Translations
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui as OmarchyUi

OmarchyUi.BarWidget {
    id: root
    moduleName: "a-weather-app.weather"
    // Omarchy injects a host with colors/font/tooltip methods; its base API is QtObject.
    readonly property var barHost: root.bar
    readonly property var fontTokens: Commons.Style.font
    readonly property var popupColors: Commons.Color.popups
    readonly property var barColors: Commons.Color.bar
    // Resolve from this entry point, never the shared shell's working directory.
    // Explicit settings remain supported for earlier development installations.
    readonly property string projectPath: safePath(setting("projectPath", sourceRoot()))
    readonly property string statePath: safePath(setting("statePath", defaultStatePath()))
    readonly property string instance: safeSelector(setting("instance", ""), /^[a-f0-9]+_[0-9]+_[0-9]+$/)
    readonly property string output: safeSelector(setting("output", ""), /^[A-Za-z0-9_.:-]{1,128}$/)
    readonly property bool configured: projectPath !== "" && statePath !== ""
    readonly property bool opened: windowVisible
    property bool windowVisible: false
    property bool windowActionsSupported: false
    property var compactWeather: null
    property string freshness: "unavailable"
    readonly property bool compact: setting("compact", false) === true && compactWeather !== null
    readonly property bool canSetCompact: !!(barHost && barHost.shell && typeof barHost.shell.updateEntryInline === "function")
    readonly property string alertBadge: !compact || compactWeather.alert_count === 0 ? "" : compactWeather.alert_count === null ? "?" : compactWeather.alert_count > 99 ? "99+" : String(compactWeather.alert_count)
    readonly property string displayLabel: (vertical ? (compact ? conditionIcon() : "☁") : compact ? conditionIcon() + " " + compactWeather.temperature + (freshness === "stale" ? " ◷" : "") : label) + (updateNotice ? " ↑" : "")
    readonly property string shellLanguage: Commons.I18n.language
    readonly property var languageEnvironment: ({
            LANGUAGE: root.shellLanguage
        })
    // Keep translations inline-compatible with older verified runtime bundles.
    // Omarchy owns the live language selection; a saved app preference still
    // takes precedence when the bounded bar helper returns its snapshot.
    property string language: Translations.detect([root.shellLanguage])
    onShellLanguageChanged: {
        language = Translations.detect([shellLanguage]);
        refresh();
    }
    function tr(source, args) {
        return Translations.text(language, source, args);
    }
    function setCompact(value) {
        if (typeof value !== "boolean" || !canSetCompact)
            return false;
        const entry = Object.assign({}, root.settings, {
            compact: value
        });
        if (root.barHost.shell.updateEntryInline(root.moduleName, entry) !== true)
            return false;
        root.settings = entry;
        return true;
    }
    function conditionIcon() {
        if (!compactWeather)
            return "☁";
        const night = !compactWeather.is_day;
        // Nerd Fonts weather glyphs used by Omarchy's built-in weather panel.
        switch (compactWeather.condition) {
        case "clear":
            return night ? "" : "";
        case "partly_cloudy":
            return night ? "" : "";
        case "cloudy":
            return "";
        case "fog":
            return night ? "" : "";
        case "drizzle":
            return night ? "" : "";
        case "rain":
            return "";
        case "snow":
            return "";
        case "sleet":
            return "";
        case "thunderstorm":
            return "";
        default:
            return "?";
        }
    }
    property string label: "A Weather App"
    property string tooltip: tr("Open A Weather App to choose a location")
    property string buffer: ""
    property bool rejected: false
    property bool pendingOpen: false
    property bool pendingToggle: false
    property bool launchToggle: false
    property bool pendingRead: false
    property int visibilityReads: 0
    property var update: ({
            state: "unsupported",
            installed: "",
            available: "",
            message: tr("Open the app for version information"),
            checked_at: 0
        })
    property bool manualUpdateCheck: false
    property bool waitingForUpdater: false
    property string updateError: ""
    readonly property bool updateBusy: updateInstaller.running || waitingForUpdater || ["downloading", "verifying", "restarting"].indexOf(update.state) >= 0
    readonly property bool updateNotice: ["available", "failed", "rolled_back", "downloading", "verifying", "restarting"].indexOf(update.state) >= 0
    implicitWidth: barContent.implicitWidth + Commons.Style.space(14)
    implicitHeight: barSize
    activeFocusOnTab: configured
    Accessible.role: Accessible.Button
    Accessible.name: tr("Toggle A Weather App window")
    Accessible.description: plain(tooltip, 256)
    Accessible.onPressAction: activateWidget()
    Keys.onReturnPressed: activateWidget()
    Keys.onEnterPressed: activateWidget()
    Keys.onSpacePressed: activateWidget()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Menu) {
            updatePopup.open = !updatePopup.open;
            event.accepted = true;
        }
    }

    function activateWidget() {
        if (updateNotice)
            updatePopup.open = !updatePopup.open;
        else
            toggle();
    }

    function safePath(value) {
        return typeof value === "string" && value.length > 1 && value.length <= 4096 && /^\/[^\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]+$/.test(value) && value.split("/").indexOf("..") === -1 ? value : "";
    }
    function sourceRoot() {
        const url = Qt.resolvedUrl("../../").toString();
        if (!url.startsWith("file:///"))
            return "";
        try {
            return safePath(decodeURIComponent(url.slice(7)).replace(/\/$/, ""));
        } catch (error) {
            return "";
        }
    }
    function defaultStatePath() {
        const state = Quickshell.env("XDG_STATE_HOME");
        const home = safePath(Quickshell.env("HOME"));
        // An invalid explicitly supplied XDG path is refused, not silently ignored.
        const base = state ? safePath(state) : (home ? home.replace(/\/$/, "") + "/.local/state" : "");
        return base && base.startsWith("/") ? base.replace(/\/$/, "") + "/a-weather-app" : "";
    }
    function safeSelector(value, expression) {
        return typeof value === "string" && value.length <= 256 && expression.test(value) ? value : "";
    }
    function plain(value, limit) {
        return typeof value === "string" ? value.replace(/[<>&\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g, "").slice(0, limit) : "";
    }
    function refresh() {
        if (!configured)
            return;
        if (reader.running) {
            pendingRead = true;
            return;
        }
        pendingRead = false;
        buffer = "";
        rejected = false;
        reader.running = true;
        readDeadline.restart();
    }
    function settleVisibility() {
        // Window events are asynchronous. Observe a bounded startup/activation
        // window rather than waiting for the ordinary 30-second weather poll.
        visibilityReads = windowActionsSupported ? 12 : 1;
        visibilityPoll.restart();
    }
    function open() {
        if (!configured || windowShow.running)
            return;
        if (app.running) {
            if (windowActionsSupported) {
                windowShow.running = true;
                showDeadline.restart();
            }
            return;
        }
        launchWindow(false);
    }
    function launchWindow(toggleWindow) {
        if (backgroundRefresh.running) {
            pendingOpen = true;
            pendingToggle = toggleWindow;
            backgroundRefresh.signal(15);
            refreshKill.restart();
            return;
        }
        launchToggle = toggleWindow;
        app.running = true;
        settleVisibility();
    }
    function close() {
        if (windowActionsSupported && !windowHide.running) {
            windowHide.running = true;
            hideDeadline.restart();
        } else if (!windowActionsSupported && app.running)
            app.signal(15);
    }
    function toggle() {
        if (!configured || windowToggle.running)
            return;
        if (app.running) {
            windowToggle.running = true;
            toggleDeadline.restart();
        } else
            launchWindow(true);
    }
    function acceptRead() {
        try {
            const value = JSON.parse(buffer);
            if (!value || typeof value !== "object" || Array.isArray(value) || value.schema_version !== 1 || typeof value.label !== "string" || value.label.length > 96 || typeof value.tooltip !== "string" || value.tooltip.length > 256 || ["fresh", "stale", "expired", "invalid_future", "unavailable"].indexOf(value.freshness) < 0)
                throw "invalid";
            if (typeof value.language === "string" && Translations.match(value.language) === value.language)
                language = value.language;
            label = plain(value.label, 96);
            tooltip = plain(value.tooltip, 256);
            freshness = value.freshness;
            const c = value.compact;
            compactWeather = c && typeof c === "object" && !Array.isArray(c) && typeof c.temperature === "string" && /^(?:--|-?[0-9]{1,3})°$/.test(c.temperature) && ["clear", "partly_cloudy", "cloudy", "fog", "drizzle", "rain", "snow", "sleet", "thunderstorm", "unknown"].indexOf(c.condition) >= 0 && typeof c.is_day === "boolean" && (c.alert_count === null || (typeof c.alert_count === "number" && isFinite(c.alert_count) && Math.floor(c.alert_count) === c.alert_count && c.alert_count >= 0 && c.alert_count <= 256)) ? c : null;
            windowVisible = value.window_visible === true;
            windowActionsSupported = Array.isArray(value.window_actions) && value.window_actions.length <= 3 && value.window_actions.indexOf("show") >= 0 && value.window_actions.indexOf("hide") >= 0;
            const u = value.update;
            if (u && typeof u === "object" && !Array.isArray(u) && ["idle", "current", "available", "publishing", "failed", "checking", "downloading", "verifying", "restarting", "updated", "rolled_back", "development", "unsupported"].indexOf(u.state) >= 0 && typeof u.installed === "string" && u.installed.length <= 32 && typeof u.available === "string" && u.available.length <= 32 && typeof u.message === "string" && u.message.length <= 512 && typeof u.checked_at === "number" && isFinite(u.checked_at) && u.checked_at >= 0 && Math.floor(u.checked_at) === u.checked_at) {
                update = {
                    state: u.state,
                    installed: plain(u.installed, 32),
                    available: plain(u.available, 32),
                    message: plain(u.message, 512),
                    checked_at: u.checked_at
                };
                if (["downloading", "verifying", "restarting", "failed", "rolled_back", "updated"].indexOf(u.state) >= 0) {
                    waitingForUpdater = false;
                    updaterStartDeadline.stop();
                }
            }
        } catch (error) {
            compactWeather = null;
            windowVisible = false;
            label = "—° · " + root.tr("Unavailable");
            tooltip = tr("A Weather App forecast unavailable");
        }
    }
    function refreshSaved() {
        if (configured && !backgroundRefresh.running && !app.running) {
            backgroundRefresh.running = true;
            refreshDeadline.restart();
        }
    }
    function checkUpdates(manual) {
        if (configured && !updateChecker.running && !updateBusy) {
            manualUpdateCheck = manual === true;
            updateError = "";
            updateChecker.running = true;
            updateDeadline.restart();
        }
    }
    function installUpdate() {
        if (!configured || updateBusy || update.available === "")
            return;
        updateError = "";
        updateInstaller.running = true;
    }
    onConfiguredChanged: {
        if (configured) {
            refresh();
            refreshSaved();
            checkUpdates();
        }
    }
    Component.onCompleted: {
        refresh();
        refreshSaved();
        checkUpdates();
    }
    Component.onDestruction: {
        if (windowShow.running)
            windowShow.signal(15);
        if (windowHide.running)
            windowHide.signal(15);
        if (windowToggle.running)
            windowToggle.signal(15);
        if (reader.running)
            reader.signal(15);
        if (backgroundRefresh.running)
            backgroundRefresh.signal(15);
        if (app.running)
            app.signal(15);
        if (updateChecker.running)
            updateChecker.signal(15);
        if (updateInstaller.running)
            updateInstaller.signal(15);
    }
    Timer {
        id: visibilityPoll
        interval: 250
        repeat: true
        onTriggered: {
            root.refresh();
            if (--root.visibilityReads <= 0)
                stop();
        }
    }
    Timer {
        interval: 30000
        repeat: true
        running: root.configured
        onTriggered: root.refresh()
    }
    // Watch the directory so the first controls save and atomic replacements
    // of saved settings or location/forecast data all update the bar immediately.
    // Only the bounded helper reads and validates the saved files.
    FileView {
        path: root.configured ? root.statePath : ""
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: root.refresh()
    }
    Timer {
        interval: 300000
        repeat: true
        running: root.configured
        onTriggered: root.refreshSaved()
    }
    // The helper persists the daily deadline, shared with the native app. Keep
    // update requests separate from the weather refresh's shorter deadline.
    Timer {
        interval: 3600000
        repeat: true
        running: root.configured
        onTriggered: root.checkUpdates()
    }
    Timer {
        id: updateDeadline
        interval: 30000
        onTriggered: {
            if (updateChecker.running) {
                updateChecker.signal(15);
                updateKill.restart();
            }
        }
    }
    Timer {
        id: updateKill
        interval: 1000
        onTriggered: {
            if (updateChecker.running)
                updateChecker.signal(9);
        }
    }
    Timer {
        id: updaterStartDeadline
        interval: 60000
        onTriggered: {
            root.waitingForUpdater = false;
            root.updateError = "The updater did not start. Check your connection and try again.";
        }
    }
    Timer {
        id: readDeadline
        interval: 3000
        onTriggered: {
            root.rejected = true;
            reader.signal(15);
            readKill.restart();
        }
    }
    Timer {
        id: readKill
        interval: 1000
        onTriggered: {
            if (reader.running)
                reader.signal(9);
        }
    }
    Timer {
        id: toggleDeadline
        interval: 3000
        onTriggered: {
            if (windowToggle.running)
                windowToggle.signal(9);
        }
    }
    Timer {
        id: showDeadline
        interval: 3000
        onTriggered: {
            if (windowShow.running)
                windowShow.signal(9);
        }
    }
    Timer {
        id: hideDeadline
        interval: 3000
        onTriggered: {
            if (windowHide.running)
                windowHide.signal(9);
        }
    }
    Timer {
        id: refreshDeadline
        interval: 35000
        onTriggered: {
            if (backgroundRefresh.running) {
                backgroundRefresh.signal(15);
                refreshKill.restart();
            }
        }
    }
    Timer {
        id: refreshKill
        interval: 1000
        onTriggered: {
            if (backgroundRefresh.running)
                backgroundRefresh.signal(9);
        }
    }
    Process {
        id: windowToggle
        environment: root.languageEnvironment
        // Bounded controls must never become launchers if the service exits
        // between the widget's observation and the IPC connection.
        command: {
            let args = [root.projectPath + "/a-weather-app", "--toggle-window", "--state-dir", root.statePath];
            if (root.windowActionsSupported)
                args.push("--existing-window");
            return args;
        }
        onExited: code => {
            toggleDeadline.stop();
            root.settleVisibility();
        }
    }
    Process {
        id: windowShow
        environment: root.languageEnvironment
        command: [root.projectPath + "/a-weather-app", "--show-window", "--existing-window", "--state-dir", root.statePath]
        onExited: code => {
            showDeadline.stop();
            root.settleVisibility();
        }
    }
    Process {
        id: windowHide
        environment: root.languageEnvironment
        command: [root.projectPath + "/a-weather-app", "--hide-window", "--existing-window", "--state-dir", root.statePath]
        onExited: code => {
            hideDeadline.stop();
            root.settleVisibility();
        }
    }
    Process {
        id: reader
        environment: root.languageEnvironment
        command: [root.projectPath + "/a-weather-app", "--state-dir", root.statePath, "--bar"]
        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                if (root.rejected)
                    return;
                if (chunk.length > 4096 || root.buffer.length + chunk.length > 4096) {
                    root.rejected = true;
                    root.buffer = "";
                    reader.signal(15);
                    readKill.restart();
                } else
                    root.buffer += chunk;
            }
        }
        // The fixed helper emits only a bounded fixed failure message; never
        // collect arbitrary stderr inside the shared shell process.
        onExited: code => {
            readDeadline.stop();
            readKill.stop();
            if (code === 0 && !root.rejected)
                root.acceptRead();
            else {
                root.compactWeather = null;
                root.windowVisible = false;
                root.label = "—° · " + root.tr("Unavailable");
                root.tooltip = root.tr("A Weather App forecast unavailable");
            }
            root.buffer = "";
            if (root.pendingRead)
                Qt.callLater(root.refresh);
        }
    }
    Process {
        id: updateChecker
        environment: root.languageEnvironment
        command: {
            let args = [root.projectPath + "/a-weather-app", "--state-dir", root.statePath, "--check-updates"];
            if (root.manualUpdateCheck)
                args.push("--force-update-check");
            return args;
        }
        onExited: code => {
            updateDeadline.stop();
            updateKill.stop();
            if (code !== 0 && root.manualUpdateCheck)
                root.updateError = "Could not check for updates. Check your connection and try again.";
            root.refresh();
        }
    }
    Process {
        id: updateInstaller
        environment: root.languageEnvironment
        command: [root.projectPath + "/a-weather-app", "--state-dir", root.statePath, "--install-update"]
        onExited: code => {
            if (code === 0) {
                root.waitingForUpdater = true;
                updaterStartDeadline.restart();
            } else
                root.updateError = "Update could not start. Check your connection and ensure the plugin has no local changes, then try again.";
            root.refresh();
        }
    }
    Process {
        id: backgroundRefresh
        environment: root.languageEnvironment
        command: [root.projectPath + "/a-weather-app", "--state-dir", root.statePath, "--refresh-bar"]
        onExited: code => {
            refreshDeadline.stop();
            refreshKill.stop();
            root.refresh();
            if (root.pendingOpen) {
                root.pendingOpen = false;
                const toggleWindow = root.pendingToggle;
                root.pendingToggle = false;
                Qt.callLater(() => root.launchWindow(toggleWindow));
            }
        }
    }
    Process {
        id: app
        environment: root.languageEnvironment
        command: {
            let args = [root.projectPath + "/a-weather-app", "--state-dir", root.statePath];
            if (root.windowActionsSupported)
                args.push(root.launchToggle ? "--toggle-window" : "--show-window");
            if (root.instance !== "")
                args.push("--instance", root.instance);
            if (root.output !== "")
                args.push("--output", root.output);
            return args;
        }
        onExited: code => root.settleVisibility()
    }
    Row {
        id: barContent
        anchors.centerIn: parent
        spacing: Commons.Style.space(4)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.displayLabel
            color: root.vertical && root.compact && root.compactWeather.alert_count > 0 ? Commons.Color.urgent : root.barHost ? root.barHost.barForeground : root.barColors.text
            font.family: root.barHost ? root.barHost.fontFamily : "monospace"
            font.pixelSize: root.fontTokens.body
        }
        Rectangle {
            visible: !root.vertical && root.alertBadge !== ""
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: badgeText.implicitHeight + Commons.Style.space(2)
            implicitWidth: Math.max(implicitHeight, badgeText.implicitWidth + Commons.Style.space(6))
            radius: Commons.Style.cornerRadius > 0 ? height / 2 : 0
            color: "transparent"
            border.width: 1
            border.color: badgeText.color
            Text {
                id: badgeText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.alertBadge
                color: root.compactWeather && root.compactWeather.alert_count > 0 ? Commons.Color.urgent : Commons.Color.muted
                font.family: root.barHost ? root.barHost.fontFamily : "monospace"
                font.pixelSize: root.fontTokens.caption
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.configured ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            root.focus = false;
            if (mouse.button === Qt.RightButton)
                updatePopup.open = !updatePopup.open;
            else
                root.activateWidget();
        }
        onEntered: {
            if (root.barHost)
                root.barHost.showTooltip(root, root.plain(root.tooltip, 256));
        }
        onExited: {
            if (root.barHost)
                root.barHost.hideTooltip(root);
        }
    }
    OmarchyUi.PopupCard {
        id: updatePopup
        anchorItem: root
        bar: root.bar
        contentWidth: fittedContentWidth(Commons.Style.space(400))
        contentHeight: fittedContentHeight(updateColumn.implicitHeight)
        Column {
            id: updateColumn
            width: parent.width
            spacing: Commons.Style.space(10)
            Text {
                width: parent.width
                text: root.tr("A Weather App updates")
                textFormat: Text.PlainText
                color: root.popupColors.text
                font.pixelSize: root.fontTokens.body
                font.bold: true
            }
            Text {
                width: parent.width
                text: root.tr("Installed %1", [root.update.installed || root.tr("unknown")]) + (root.update.available ? " · " + root.tr("Available %1", [root.update.available]) : "")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: root.popupColors.text
                font.pixelSize: root.fontTokens.body
            }
            Text {
                width: parent.width
                text: root.tr(root.updateError) || (updateInstaller.running ? root.tr("Downloading and verifying the update…") : root.waitingForUpdater ? root.tr("Starting the update…") : updateChecker.running ? root.tr("Checking for updates…") : Translations.updateMessage(root.language, root.update))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: root.popupColors.text
                font.pixelSize: root.fontTokens.body
            }
            OmarchyUi.Button {
                text: root.tr("Update and restart")
                visible: root.update.available !== ""
                enabled: !root.updateBusy && !updateChecker.running
                focusable: true
                bordered: true
                onClicked: root.installUpdate()
            }
            OmarchyUi.Button {
                text: root.tr("Check for updates")
                enabled: !root.updateBusy && !updateChecker.running && root.update.state !== "development"
                focusable: true
                bordered: true
                onClicked: root.checkUpdates(true)
            }
            OmarchyUi.Button {
                text: root.tr("Open forecast")
                enabled: !root.updateBusy
                focusable: true
                onClicked: {
                    updatePopup.open = false;
                    root.open();
                }
            }
            OmarchyUi.Toggle {
                width: parent.width
                label: root.tr("Compact bar display")
                description: root.tr("Full details in the tooltip")
                checked: root.setting("compact", false) === true
                enabled: root.canSetCompact
                onClicked: root.setCompact(!checked)
            }
            OmarchyUi.Button {
                text: root.tr("Close")
                focusable: true
                onClicked: updatePopup.open = false
            }
        }
    }
}
