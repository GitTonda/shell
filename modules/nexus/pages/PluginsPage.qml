pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Plugins
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    // Every plugin found on disk, enabled or not, as plain objects for the grid
    // Plugins.plugins only changes when the set of plugins does, so also depend on the enabled
    // list and the revision (bumped on reparse) to pick up enable toggles and manifest edits
    readonly property var installedPlugins: Plugins.entryPointsRevision < 0 || Plugins.enabled.length < 0 ? [] : Plugins.plugins.map(p => ({
                id: p.id,
                name: p.name || p.id,
                author: p.author,
                version: p.version,
                icon: p.icon,
                description: p.description,
                error: p.error,
                valid: p.valid,
                enabled: p.enabled,
                manifest: p,
                installed: true
            }))

    function openPlugin(plugin: PluginManifest): void {
        nState.selectedPlugin = plugin;
        nState.openSubPage(1);
    }

    title: Tr.tr("Plugins")
    maxWidth: Tokens.sizes.nexus.maxContentWidth * 2
    horizontalPadding: Tokens.padding.extraLarge

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Installed
        SectionHeader {
            first: true
            text: Tr.tr("Installed plugins")
            color: Colours.palette.m3onSurface
            font: Tokens.font.title.medium
        }

        // Empty state
        StyledText {
            Layout.topMargin: Tokens.spacing.large
            Layout.alignment: Qt.AlignHCenter
            visible: root.installedPlugins.length === 0
            text: Tr.tr("No plugins found in %1").arg("~/.local/share/caelestia/plugins")
            color: Colours.palette.m3outline
            font: Tokens.font.body.medium
        }

        PluginGrid {
            visible: root.installedPlugins.length > 0
            plugins: root.installedPlugins
        }

        // Install from a git URL. There is no registry to browse, so this is the store.
        SectionHeader {
            text: Tr.tr("Install from URL")
            color: Colours.palette.m3onSurface
            font: Tokens.font.title.medium
        }

        TextFieldRow {
            id: urlRow

            first: true
            label: Tr.tr("Git repository")
            subtext: Tr.tr("Plugins run code inside your shell: install only from sources you trust")
            errorText: Tr.tr("Use an https://, git@ or file:/// URL")
            placeholderText: "https://github.com/owner/plugin"
            validate: url => PluginInstaller.isValidUrl(url)

            Connections {
                target: urlRow.field

                function onAccepted(): void {
                    if (!installRow.disabled)
                        PluginInstaller.install(installRow.url);
                }
            }
        }

        RowButton {
            id: installRow

            readonly property string url: urlRow.field.text.trim()
            readonly property bool forInstall: PluginInstaller.action === "install"

            Layout.fillWidth: true
            last: true
            icon: PluginInstaller.busy && forInstall ? "hourglass_top" : "download"
            text: PluginInstaller.busy && forInstall ? Tr.tr("Installing %1…").arg(PluginInstaller.target) : url && PluginInstaller.nameFor(url) ? Tr.tr("Install into %1").arg(`plugins/${PluginInstaller.nameFor(url)}`) : Tr.tr("Install")
            subtext: forInstall && PluginInstaller.message ? PluginInstaller.message : Tr.tr("Cloned into ~/.local/share/caelestia/plugins, then listed above, disabled")
            subLabel.color: forInstall && PluginInstaller.failed ? Colours.palette.m3error : Colours.palette.m3outline
            disabled: PluginInstaller.busy || !PluginInstaller.isValidUrl(url) || !PluginInstaller.nameFor(url)
            onClicked: {
                if (disabled)
                    return;
                PluginInstaller.install(url);
            }
        }

        Connections {
            target: PluginInstaller

            function onFinished(action: string, target: string, ok: bool): void {
                if (action === "install" && ok)
                    urlRow.clear();
            }
        }

        // Repeater {
        //     model: root.enabledList

        //     NavRow {
        //         required property PluginManifest modelData
        //         required property int index

        //         first: index === 0
        //         last: index === root.enabledList.length - 1
        //         icon: modelData.icon || "extension"
        //         label: modelData.name
        //         status: Tr.tr("%1 · v%2").arg(modelData.author).arg(modelData.version)
        //         onClicked: root.openPlugin(modelData)
        //     }
        // }

        // // Available
        // SectionHeader {
        //     visible: root.availableList.length
        //     text: Tr.tr("Available")
        // }

        // Repeater {
        //     model: root.availableList

        //     NavRow {
        //         required property PluginManifest modelData
        //         required property int index

        //         first: index === 0
        //         last: index === root.availableList.length - 1
        //         icon: "extension_off"
        //         label: modelData.name
        //         status: Tr.tr("%1 · v%2").arg(modelData.author).arg(modelData.version)
        //         onClicked: root.openPlugin(modelData)
        //     }
        // }

        // // Issues
        // SectionHeader {
        //     visible: root.issueList.length
        //     text: Tr.tr("Issues")
        // }

        // Repeater {
        //     model: root.issueList

        //     InfoRow {
        //         required property PluginManifest modelData
        //         required property int index

        //         first: index === 0
        //         last: index === root.issueList.length - 1
        //         icon: "error"
        //         iconColour: Colours.palette.m3error
        //         label: modelData.name || modelData.dir
        //         subtext: modelData.error
        //     }
        // }
    }

    component PluginGrid: LazyGridView {
        id: grid

        property alias plugins: model.values

        Layout.fillWidth: true
        implicitHeight: animatedContentHeight

        cellWidth: 300 // Minimum cell width, elements stretch to fill complete view width
        rowSpacing: Tokens.spacing.large
        columnSpacing: Tokens.spacing.large
        estimatedRowHeight: 426 // Height per plugin card with default tokens and 2 line description, at nexus initial size

        asynchronous: true
        cacheBuffer: 400
        readyDelay: 1

        // Expressive default spatial spring params
        stiffness: 380
        damping: 0.8

        enterDuration: Tokens.anim.durations.expressiveDefaultEffects
        removeDuration: Tokens.anim.durations.expressiveDefaultEffects
        easing: Tokens.anim.expressiveDefaultEffects

        useCustomViewport: true
        viewport: {
            tWatcher.transform; // mapToItem is not reactive so use this to trigger updates
            return Qt.rect(0, root.flickable.contentY - mapToItem(root.flickable.contentItem, 0, 0).y, width, root.flickable.height);
        }

        model: ScriptModel {
            id: model
        }

        delegate: PluginCard {}

        // Frame animation to trigger move/resize springs
        FrameAnimation {
            running: grid.animating
            onTriggered: grid.step(frameTime)
        }

        TransformWatcher {
            id: tWatcher

            a: root.flickable.contentItem
            b: grid
        }
    }

    component PluginCard: StyledRect {
        id: plugin

        required property int index
        required property var modelData

        // TODO: it won't have the installed property, it would be more like checking instanceof PluginManifest vs another type
        readonly property bool isInstalled: modelData.installed ?? false

        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.extraLarge

        implicitHeight: heroWrapper.implicitHeight + detailLayout.implicitHeight + detailLayout.anchors.topMargin + detailLayout.anchors.margins

        ClipRect {
            id: heroWrapper

            anchors.left: parent.left
            anchors.right: parent.right
            implicitHeight: width * 9 / 16

            color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
            radius: Tokens.rounding.extraLarge

            MaterialIcon {
                anchors.centerIn: parent
                text: plugin.modelData.icon || "extension"
                color: Colours.palette.m3outline
                fontStyle: Tokens.font.icon.extraLarge
                opacity: 1 - heroImage.opacity
            }

            Image {
                id: heroImage

                anchors.fill: parent
                source: plugin.modelData.image ?? ""
                retainWhileLoading: true
                opacity: status === Image.Ready ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
        }

        ColumnLayout {
            id: detailLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: heroWrapper.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padding.large
            anchors.topMargin: Tokens.spacing.medium

            spacing: Tokens.spacing.extraSmall

            StyledText {
                Layout.fillWidth: true
                text: plugin.modelData.name
                font: Tokens.font.title.builders.medium.width(110).build()
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            StyledText {
                Layout.topMargin: -parent.spacing / 2
                Layout.fillWidth: true
                text: plugin.modelData.version ? Tr.tr("By %1 · v%2").arg(plugin.modelData.author).arg(plugin.modelData.version) : Tr.tr("By %1").arg(plugin.modelData.author)
                color: Colours.palette.m3outline
                font: Tokens.font.body.small
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            StyledText {
                Layout.topMargin: Tokens.spacing.extraSmall
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: plugin.modelData.description ?? ""
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            Flow {
                Layout.topMargin: Tokens.spacing.small
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: plugin.modelData.tags ?? []

                    StyledRect {
                        required property string modelData

                        color: Colours.palette.m3tertiaryContainer
                        radius: Tokens.rounding.full

                        implicitWidth: tagText.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: tagText.implicitHeight + Tokens.padding.extraSmall * 2

                        StyledText {
                            id: tagText

                            anchors.centerIn: parent
                            text: parent.modelData
                            color: Colours.palette.m3onTertiaryContainer
                            font: Tokens.font.label.small
                        }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: text.length > 0
                text: plugin.modelData.error ?? ""
                color: Colours.palette.m3error
                font: Tokens.font.body.small
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            ButtonRow {
                Layout.topMargin: Tokens.spacing.medium
                Layout.fillWidth: true

                visible: plugin.isInstalled
                spacing: Tokens.spacing.extraSmall

                TextButton {
                    isRound: true
                    shapeMorph: true
                    fillWidth: true
                    isToggle: true
                    checked: plugin.modelData.enabled ?? false
                    disabled: !(plugin.modelData.valid ?? false) && !checked
                    text: checked ? Tr.tr("Enabled") : Tr.tr("Disabled")
                    font: Tokens.font.body.builders.small.width(110).build()
                    onClicked: Plugins.setPluginEnabled(plugin.modelData.id, !checked)
                }

                IconButton {
                    isRound: true
                    shapeMorph: true
                    icon: "settings"
                    type: IconButton.Tonal
                    implicitWidth: implicitHeight + Tokens.padding.small * 2
                    onClicked: root.openPlugin(plugin.modelData.manifest)
                }
            }

            Loader {
                Layout.topMargin: Tokens.spacing.medium
                Layout.fillWidth: true

                active: !plugin.isInstalled
                visible: active

                sourceComponent: ButtonRow {
                    spacing: Tokens.spacing.extraSmall

                    TextButton {
                        isRound: true
                        shapeMorph: true
                        fillWidth: true
                        text: Tr.tr("Install")
                        font: Tokens.font.body.builders.small.width(110).build()
                    }

                    IconButton {
                        isRound: true
                        shapeMorph: true
                        icon: "home"
                        type: IconButton.Tonal
                        implicitWidth: implicitHeight + Tokens.padding.small * 2
                    }
                }
            }
        }
    }
}
