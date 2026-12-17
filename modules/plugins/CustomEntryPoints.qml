pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Plugins

// Creates every enabled "custom" entry point: components with no place in the shell's layout,
// such as overlay windows. Each object gets `entryPoint` and `settings`, if it declares them,
// and is destroyed and recreated when its plugin reloads or is disabled.
Scope {
    id: root

    Instantiator {
        model: ScriptModel {
            objectProp: "key"
            values: Plugins.entryPoints(EntryPointType.Custom).map(entryPoint => ({
                        key: `${entryPoint.plugin?.id}:${entryPoint.source}:${entryPoint.plugin?.generation}`,
                        entryPoint
                    }))
        }

        delegate: QtObject {
            id: holder

            required property var modelData
            property QtObject object

            Component.onCompleted: {
                const entryPoint = modelData.entryPoint;
                const url = entryPoint.plugin?.sourceUrl(entryPoint.source);
                if (!url)
                    return;
                const comp = Qt.createComponent(url);
                const create = () => {
                    if (comp.status === Component.Error) {
                        console.warn(logCat, "Failed to load", url, comp.errorString());
                        return;
                    }
                    const obj = comp.createObject(root);
                    if (!obj) {
                        console.warn(logCat, "Failed to create", url, comp.errorString());
                        return;
                    }
                    if ("entryPoint" in obj)
                        obj.entryPoint = entryPoint;
                    if ("settings" in obj)
                        obj.settings = entryPoint.plugin?.settings ?? null;
                    holder.object = obj;
                };
                if (comp.status === Component.Loading)
                    comp.statusChanged.connect(create);
                else
                    create();
            }

            Component.onDestruction: object?.destroy()
        }
    }

    LoggingCategory {
        id: logCat

        name: "caelestia.plugins.custom"
        defaultLogLevel: LoggingCategory.Info
    }
}
