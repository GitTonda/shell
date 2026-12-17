pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Plugins
import qs.components
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property PluginManifest plugin: nState.selectedPlugin as PluginManifest
    readonly property SettingsObject settings: plugin?.settings ?? null
    readonly property list<string> keys: settings?.keys() ?? []

    onPluginChanged: {
        // Auto close when the plugin goes away (deleted or renamed on disk)
        if (!plugin)
            nState.closeSubPage();
    }

    title: plugin?.name ?? Tr.tr("Plugin")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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

        // Settings declared by the plugin
        SectionHeader {
            visible: root.keys.length > 0
            text: Tr.tr("Settings")
        }

        StyledText {
            Layout.leftMargin: Tokens.padding.small
            visible: root.keys.length === 0
            text: root.plugin?.enabled ? Tr.tr("This plugin has no settings") : Tr.tr("Enable the plugin to change its settings")
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
        }

        Repeater {
            model: root.keys

            Loader {
                id: row

                required property string modelData
                required property int index

                readonly property SettingMeta meta: root.settings?.metaFor(modelData) ?? null
                readonly property var value: root.settings ? root.settings[modelData] : undefined
                readonly property string label: meta?.label || modelData
                readonly property string subtext: meta?.description ?? ""
                readonly property bool first: index === 0
                readonly property bool last: index === root.keys.length - 1

                function set(v: var): void {
                    root.settings[modelData] = v;
                }

                Layout.fillWidth: true
                visible: !(meta?.disabled ?? false)

                sourceComponent: {
                    const type = meta?.inputType ?? SettingMeta.Default;
                    if (type === SettingMeta.Switch || (type === SettingMeta.Default && typeof value === "boolean"))
                        return toggleComp;
                    if (type === SettingMeta.SpinBox || type === SettingMeta.Slider || (type === SettingMeta.Default && typeof value === "number"))
                        return stepperComp;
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
                        // An unset range on the meta reads as 0..0
                        from: row.meta && row.meta.max > row.meta.min ? row.meta.min : 0
                        to: row.meta && row.meta.max > row.meta.min ? row.meta.max : 9999
                        stepSize: row.meta?.step || 1
                        onMoved: v => row.set(v)
                    }
                }

                Component {
                    id: textComp

                    TextFieldRow {
                        first: row.first
                        last: row.last
                        label: row.label
                        subtext: row.subtext
                        value: row.value === undefined ? "" : String(row.value)
                        onEditingFinished: v => row.set(v)
                    }
                }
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
}
