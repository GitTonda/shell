pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Plugins
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property PluginManifest plugin: nState.selectedPlugin as PluginManifest
    readonly property SettingsObject settings: plugin?.settings ?? null
    // Nested settings objects have no row of their own, so they are left out
    readonly property list<string> keys: (settings?.keys() ?? []).filter(k => !isNested(settings[k]))
    readonly property bool hasCustomUi: !!plugin?.settingsUiSource

    // The values a fresh settings object starts with, for "Reset to defaults"
    property var defaults: ({})
    readonly property bool changedFromDefaults: {
        CUtils.dependency(root.settingsRevision);
        return keys.some(k => k in defaults && !sameValue(settings[k], defaults[k]));
    }
    property int settingsRevision

    // Bar entries, status icons and quick toggles this plugin can place, with the list each goes in
    readonly property var placeables: (plugin?.entryPoints ?? []).filter(e => placementFor(e.type)).map(e => ({
                id: e.properties.name,
                type: e.type,
                placement: placementFor(e.type)
            }))

    function placementFor(type: int): var {
        switch (type) {
        case EntryPointType.BarEntry:
            return {
                where: Tr.tr("bar"),
                read: () => Config.bar.entries,
                write: () => GlobalConfig.bar.entries
            };
        case EntryPointType.StatusIcon:
            return {
                where: Tr.tr("status icons"),
                read: () => Config.bar.statusIcons,
                write: () => GlobalConfig.bar.statusIcons
            };
        case EntryPointType.QuickToggle:
            return {
                where: Tr.tr("quick toggles"),
                read: () => Config.utilities.quickToggles,
                write: () => GlobalConfig.utilities.quickToggles
            };
        }
        return null;
    }

    function isNested(value: var): bool {
        return value instanceof SettingsObject;
    }

    function isColour(value: var): bool {
        return typeof value === "object" && value !== null && "r" in value && "g" in value && "b" in value && "a" in value;
    }

    function sameValue(a: var, b: var): bool {
        if (isColour(a) || isColour(b))
            return String(a) === String(b);
        return JSON.stringify(a) === JSON.stringify(b);
    }

    function prettyId(id: string): string {
        const label = id.replace(/([A-Z])/g, " $1");
        return label.charAt(0).toUpperCase() + label.slice(1).toLowerCase();
    }

    // Build a throwaway settings object from the plugin's settings file and read its values
    function loadDefaults(): void {
        defaults = {};
        const source = plugin?.settingsSource;
        if (!source)
            return;
        const comp = Qt.createComponent(source, Component.PreferSynchronous);
        if (comp.status !== Component.Ready) {
            comp.destroy();
            return;
        }
        const fresh = comp.createObject(null);
        if (fresh) {
            const map = {};
            for (const k of fresh.keys())
                if (!isNested(fresh[k]))
                    map[k] = isColour(fresh[k]) ? String(fresh[k]) : fresh[k];
            defaults = map;
            fresh.destroy();
        }
        comp.destroy();
    }

    function resetToDefaults(): void {
        for (const k of keys)
            if (k in defaults)
                settings[k] = defaults[k];
    }

    onPluginChanged: {
        // Auto close when the plugin goes away (deleted or renamed on disk)
        if (!plugin)
            nState.closeSubPage();
        else
            loadDefaults();
    }

    title: plugin?.name ?? Tr.tr("Plugin")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Connections {
            target: root.settings

            function onChanged(): void {
                root.settingsRevision++;
            }
        }

        Connections {
            target: root.plugin

            function onGenerationChanged(): void {
                root.loadDefaults();
            }
        }

        Connections {
            target: PluginInstaller

            function onFinished(action: string, target: string, ok: bool): void {
                if (action === "uninstall" && ok && target === root.plugin?.id)
                    nState.closeSubPage();
            }
        }

        // Header
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.large
            spacing: Tokens.spacing.large

            MaterialIcon {
                text: root.plugin?.icon || "extension"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.extraLarge
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                StyledText {
                    Layout.fillWidth: true
                    text: root.plugin?.name ?? ""
                    font: Tokens.font.title.medium
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.plugin ? [root.plugin.id, root.plugin.version ? `v${root.plugin.version}` : ""].filter(s => s).join(" · ") : ""
                    color: Colours.palette.m3outline
                    font: Tokens.font.body.small
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text
                    text: root.plugin?.description ?? ""
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }
            }
        }

        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Enabled")
            subtext: root.plugin?.error || Tr.tr("Load this plugin's bar entries, popouts and toggles")
            enabled: (root.plugin?.valid ?? false) || checked
            checked: root.plugin?.enabled ?? false
            onToggled: Plugins.setPluginEnabled(root.plugin.id, checked)
        }

        // Where the plugin's entries show up
        SectionHeader {
            visible: root.placeables.length > 0
            text: Tr.tr("Placement")
        }

        Repeater {
            model: root.placeables

            PlacementRows {}
        }

        // Settings declared by the plugin
        SectionHeader {
            visible: root.keys.length > 0 || root.hasCustomUi
            text: Tr.tr("Settings")
        }

        StyledText {
            Layout.leftMargin: Tokens.padding.small
            visible: root.keys.length === 0 && !root.hasCustomUi
            text: root.plugin?.enabled ? Tr.tr("This plugin has no settings") : Tr.tr("Enable the plugin to change its settings")
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
        }

        // The plugin's own settings page replaces the generated rows. Sized by a plain Item, as a
        // Layout root in the plugin would report its own implicit width.
        Item {
            Layout.fillWidth: true
            visible: root.hasCustomUi && root.settings
            implicitHeight: customUi.item?.implicitHeight ?? 0

            Loader {
                id: customUi

                anchors.left: parent.left
                anchors.right: parent.right
                active: parent.visible
                source: root.plugin?.settingsUiSource ?? ""
                onLoaded: {
                    if ("settings" in item)
                        item.settings = Qt.binding(() => root.settings);
                    if ("plugin" in item)
                        item.plugin = Qt.binding(() => root.plugin);
                }
            }
        }

        Repeater {
            model: root.hasCustomUi ? [] : root.keys

            SettingRow {}
        }

        RowButton {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            visible: root.keys.length > 0 && Object.keys(root.defaults).length > 0
            first: true
            last: true
            icon: "restart_alt"
            text: Tr.tr("Reset to defaults")
            subtext: root.changedFromDefaults ? Tr.tr("Put every setting back to the plugin's default") : Tr.tr("All settings are at their defaults")
            disabled: !root.changedFromDefaults
            onClicked: root.resetToDefaults()
        }

        // Update and uninstall, only for plugins in the user's data folder
        SectionHeader {
            visible: PluginInstaller.isManaged(root.plugin)
            text: Tr.tr("Manage")
        }

        RowButton {
            readonly property bool forThis: PluginInstaller.action === "update" && PluginInstaller.target === root.plugin?.id

            Layout.fillWidth: true
            visible: PluginInstaller.isManaged(root.plugin)
            first: true
            icon: PluginInstaller.busy && forThis ? "hourglass_top" : "update"
            text: Tr.tr("Update")
            subtext: forThis && PluginInstaller.message ? PluginInstaller.message : Tr.tr("Pull the latest version, if it was installed from git")
            subLabel.color: forThis && PluginInstaller.failed ? Colours.palette.m3error : Colours.palette.m3outline
            disabled: PluginInstaller.busy
            onClicked: PluginInstaller.update(root.plugin)
        }

        RowButton {
            id: uninstallRow

            property bool confirming
            readonly property bool forThis: PluginInstaller.action === "uninstall" && PluginInstaller.target === root.plugin?.id

            Layout.fillWidth: true
            visible: PluginInstaller.isManaged(root.plugin)
            last: true
            icon: "delete"
            iconLabel.color: Colours.palette.m3error
            text: confirming ? Tr.tr("Click again to move it to the trash") : Tr.tr("Uninstall")
            subtext: forThis && PluginInstaller.failed ? PluginInstaller.message : Tr.tr("Disable the plugin and move its folder to the trash")
            subLabel.color: forThis && PluginInstaller.failed ? Colours.palette.m3error : Colours.palette.m3outline
            disabled: PluginInstaller.busy
            onClicked: {
                if (!confirming) {
                    confirming = true;
                    confirmTimer.restart();
                    return;
                }
                confirming = false;
                PluginInstaller.uninstall(root.plugin);
            }

            Timer {
                id: confirmTimer

                interval: 4000
                onTriggered: uninstallRow.confirming = false
            }
        }

        // Problems found while loading the plugin
        SectionHeader {
            visible: (root.plugin?.warnings.length ?? 0) > 0
            text: Tr.tr("Warnings")
        }

        Repeater {
            model: root.plugin?.warnings ?? []

            InfoRow {
                required property string modelData
                required property int index

                first: index === 0
                last: index === (root.plugin?.warnings.length ?? 0) - 1
                icon: "warning"
                iconColour: Colours.palette.m3error
                label: modelData
            }
        }
    }

    // A show toggle and a position picker for one placeable entry point
    component PlacementRows: ColumnLayout {
        id: place

        required property var modelData
        required property int index

        readonly property string entryId: modelData.id
        readonly property var placement: modelData.placement
        readonly property var values: placement.read().values
        readonly property int position: values.findIndex(e => e.id === entryId)
        readonly property bool shown: position >= 0 && values[position].enabled
        // The other entries in the list, each a place to go after
        readonly property var others: values.filter(e => e.id !== entryId)

        function setShown(on: bool): void {
            const list = placement.write();
            for (let i = 0; i < list.count; i++) {
                if (list.at(i).id === entryId) {
                    list.at(i).enabled = on;
                    return;
                }
            }
            if (!on)
                return;

            // New bar entries go just before the clock (or the status icons), the rest at the end
            let at = -1;
            if (modelData.type === EntryPointType.BarEntry) {
                at = values.findIndex(e => e.id === "clock");
                if (at < 0)
                    at = values.findIndex(e => e.id === "statusIcons");
            }
            list.insert({
                id: entryId,
                enabled: true
            }, at);
        }

        // `after` is an index into others, or -1 for the first place
        function moveAfter(after: int): void {
            if (position < 0)
                return;
            let to = 0;
            if (after >= 0) {
                const anchor = values.findIndex(e => e.id === others[after].id);
                to = anchor < position ? anchor + 1 : anchor;
            }
            if (to !== position)
                placement.write().move(position, to);
        }

        Layout.fillWidth: true
        Layout.bottomMargin: Tokens.spacing.small
        spacing: Tokens.spacing.extraSmall / 2

        ToggleRow {
            first: true
            last: !place.shown
            text: Tr.tr("Show %1 in the %2").arg(root.prettyId(place.entryId)).arg(place.placement.where)
            subtext: place.shown ? Tr.tr("Saved to shell.json") : Tr.tr("Not shown")
            checked: place.shown
            onToggled: place.setShown(checked)
        }

        Instantiator {
            id: positionItems

            property list<MenuItem> items

            model: [Tr.tr("First"), ...place.others.map(e => Tr.tr("After %1").arg(root.prettyId(e.id)))]
            onObjectAdded: items = Array.from({
                length: count
            }, (_, i) => objectAt(i)).filter(o => o)
            onObjectRemoved: items = Array.from({
                length: count
            }, (_, i) => objectAt(i)).filter(o => o)

            MenuItem {
                required property string modelData
                required property int index

                text: modelData
                icon: index === 0 ? "first_page" : "east"
                value: index - 1
            }
        }

        SelectRow {
            visible: place.shown
            last: true
            label: Tr.tr("Position")
            subtext: Tr.tr("Where it sits among the other entries")
            menuItems: positionItems.items
            active: positionItems.items[place.position <= 0 ? 0 : place.others.findIndex(e => e.id === place.values[place.position - 1].id) + 1] ?? null
            onSelected: item => place.moveAfter(item.value)
        }
    }

    // One row for a plugin setting, picked from its SettingMeta or, failing that, its value type
    component SettingRow: Loader {
        id: row

        required property string modelData
        required property int index

        readonly property SettingMeta meta: root.settings?.metaFor(modelData) ?? null
        readonly property var value: {
            CUtils.dependency(root.settingsRevision);
            return root.settings ? root.settings[modelData] : undefined;
        }
        readonly property string label: meta?.label || root.prettyId(modelData)
        readonly property string subtext: meta?.description ?? ""
        readonly property bool first: index === 0
        readonly property bool last: index === root.keys.length - 1
        // An unset range on the meta reads as 0..0
        readonly property bool hasRange: !!meta && meta.max > meta.min
        readonly property real min: hasRange ? meta.min : 0
        readonly property real max: hasRange ? meta.max : 100

        function set(v: var): void {
            root.settings[modelData] = v;
        }

        Layout.fillWidth: true
        visible: !(meta?.disabled ?? false)

        sourceComponent: {
            const type = meta?.inputType ?? SettingMeta.Default;
            if ((type === SettingMeta.SplitButton || type === SettingMeta.BlobButton) && (meta?.options.length ?? 0) > 0)
                return selectComp;
            if (type === SettingMeta.Switch || (type === SettingMeta.Default && typeof value === "boolean"))
                return toggleComp;
            if (type === SettingMeta.Slider)
                return sliderComp;
            if (type === SettingMeta.SpinBox || (type === SettingMeta.Default && typeof value === "number"))
                return stepperComp;
            if (root.isColour(value))
                return colourComp;
            return textComp;
        }

        Component {
            id: toggleComp

            ToggleRow {
                first: row.first
                last: row.last
                text: row.label
                subtext: row.subtext
                checked: !!row.value
                onToggled: row.set(checked)
            }
        }

        Component {
            id: stepperComp

            StepperRow {
                first: row.first
                last: row.last
                label: row.label
                subtext: row.subtext
                value: Number(row.value) || 0
                from: row.hasRange ? row.min : 0
                to: row.hasRange ? row.max : 9999
                stepSize: row.meta?.step || 1
                onMoved: v => row.set(v)
            }
        }

        Component {
            id: sliderComp

            SliderRow {
                readonly property real step: row.meta?.step || 0
                readonly property bool integral: Number.isInteger(row.min) && Number.isInteger(row.max) && Number.isInteger(step || 1)

                first: row.first
                last: row.last
                icon: row.meta?.icon || "tune"
                label: row.label
                valueLabel: integral ? String(Math.round(Number(row.value) || 0)) : (Number(row.value) || 0).toFixed(2)
                value: ((Number(row.value) || 0) - row.min) / (row.max - row.min)
                onMoved: v => {
                    let real = row.min + v * (row.max - row.min);
                    if (step > 0)
                        real = row.min + Math.round((real - row.min) / step) * step;
                    row.set(integral ? Math.round(real) : real);
                }
            }
        }

        Component {
            id: selectComp

            SelectRow {
                id: select

                // Number values pick by index, anything else stores the option text
                readonly property bool byIndex: typeof row.value === "number"

                first: row.first
                last: row.last
                label: row.label
                subtext: row.subtext
                menuItems: optionItems.items
                active: optionItems.items[byIndex ? row.value : (row.meta?.options ?? []).indexOf(String(row.value))] ?? null
                fallbackText: String(row.value ?? "")
                onSelected: item => row.set(byIndex ? item.value : item.text)

                Instantiator {
                    id: optionItems

                    property list<MenuItem> items

                    model: row.meta?.options ?? []
                    onObjectAdded: items = Array.from({
                        length: count
                    }, (_, i) => objectAt(i)).filter(o => o)
                    onObjectRemoved: items = Array.from({
                        length: count
                    }, (_, i) => objectAt(i)).filter(o => o)

                    MenuItem {
                        required property string modelData
                        required property int index

                        text: modelData
                        icon: row.meta?.optionIcons[index] ?? ""
                        value: index
                    }
                }
            }
        }

        Component {
            id: colourComp

            ConnectedRect {
                first: row.first
                last: row.last
                Layout.fillWidth: true
                implicitHeight: colourLayout.implicitHeight + Tokens.padding.medium + Tokens.padding.large * 2 - colourField.verticalPadding * 2

                RowLayout {
                    id: colourLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: row.label
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: text
                            text: colourField.valid ? row.subtext : Tr.tr("Use #rrggbb or #aarrggbb")
                            color: colourField.valid ? Colours.palette.m3outline : Colours.palette.m3error
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    StyledRect {
                        implicitWidth: colourField.implicitHeight
                        implicitHeight: colourField.implicitHeight
                        radius: Tokens.rounding.full
                        color: row.value
                        border.width: 1
                        border.color: Colours.palette.m3outlineVariant
                    }

                    StyledTextField {
                        id: colourField

                        Layout.preferredWidth: Tokens.sizes.nexus.smallTextFieldWidth
                        verticalPadding: Tokens.padding.small
                        text: String(row.value)
                        validate: /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/
                        onEditingFinished: {
                            if (valid)
                                row.set(Qt.color(text));
                        }
                    }
                }
            }
        }

        Component {
            id: textComp

            TextFieldRow {
                first: row.first
                last: row.last
                label: row.label
                subtext: row.subtext
                value: row.value === undefined || row.value === null ? "" : String(row.value)
                onEditingFinished: v => row.set(v)
            }
        }
    }
}
