pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Plugins

// Installs plugins from git URLs, updates git checkouts and moves plugins to the trash.
// Every command gets user input as positional arguments, never spliced into a shell string.
Singleton {
    id: root

    readonly property string pluginsRoot: `${Quickshell.env("XDG_DATA_HOME") || `${Quickshell.env("HOME")}/.local/share`}/caelestia/plugins`
    readonly property string stagingRoot: `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/caelestia/plugin-install`

    readonly property bool busy: proc.running
    // What is running or last ran: "install", "update" or "uninstall"
    property string action
    // The plugin id (update/uninstall) or folder name (install) the action is for
    property string target
    property string message
    property bool failed

    signal finished(action: string, target: string, ok: bool)

    // https://host/owner/repo(.git), git@host:owner/repo(.git) or file:///path
    function isValidUrl(url: string): bool {
        return /^(https:\/\/[^\s/]+\/\S+|git@[^\s:]+:\S+|file:\/\/\/\S+)$/.test(url.trim());
    }

    // Folder name for a URL: its last path segment without .git, limited to safe characters
    function nameFor(url: string): string {
        const last = url.trim().replace(/\/+$/, "").split(/[\/:]/).pop() ?? "";
        const name = last.replace(/\.git$/, "").replace(/[^A-Za-z0-9._-]/g, "");
        return name === "." || name === ".." ? "" : name;
    }

    // Only plugins in the user data folder are ours to update or remove
    function isManaged(plugin: PluginManifest): bool {
        return !!plugin && plugin.dir.startsWith(`${pluginsRoot}/`);
    }

    function install(url: string): void {
        url = url.trim();
        const name = nameFor(url);
        if (busy || !isValidUrl(url) || !name)
            return;
        run("install", name, ["bash", "-c", installScript, "install", url, name, pluginsRoot, `${stagingRoot}/${name}`]);
    }

    function update(plugin: PluginManifest): void {
        if (busy || !isManaged(plugin))
            return;
        run("update", plugin.id, ["bash", "-c", updateScript, "update", plugin.dir]);
    }

    function uninstall(plugin: PluginManifest): void {
        if (busy || !isManaged(plugin))
            return;
        if (plugin.enabled)
            Plugins.setPluginEnabled(plugin.id, false);
        run("uninstall", plugin.id, ["gio", "trash", "--", plugin.dir]);
    }

    function run(newAction: string, newTarget: string, command: list<string>): void {
        action = newAction;
        target = newTarget;
        message = "";
        failed = false;
        proc.command = command;
        proc.running = true;
    }

    readonly property string installScript: `set -euo pipefail
url=$1 name=$2 root=$3 stage=$4
if [ -e "$root/$name" ]; then echo "A plugin folder named $name already exists" >&2; exit 2; fi
rm -rf -- "$stage"
mkdir -p -- "$(dirname -- "$stage")" "$root"
GIT_TERMINAL_PROMPT=0 git clone --quiet --depth 1 -- "$url" "$stage"
if [ ! -f "$stage/manifest.json" ]; then
    rm -rf -- "$stage"
    echo "No manifest.json at the top of the repository" >&2
    exit 3
fi
mv -- "$stage" "$root/$name"
echo "Installed into $root/$name"`

    readonly property string updateScript: `set -euo pipefail
dir=$1
if [ ! -d "$dir/.git" ]; then echo "Not installed from git, so there is nothing to update" >&2; exit 4; fi
before=$(git -C "$dir" rev-parse --short HEAD)
GIT_TERMINAL_PROMPT=0 git -C "$dir" pull --quiet --ff-only
after=$(git -C "$dir" rev-parse --short HEAD)
if [ "$before" = "$after" ]; then echo "Already up to date ($after)"; else echo "Updated $before → $after"; fi`

    Process {
        id: proc

        stdout: StdioCollector {
            id: out
        }
        stderr: StdioCollector {
            id: err
        }

        onExited: code => {
            const ok = code === 0;
            const errText = err.text.trim().split("\n").filter(l => l).pop() ?? "";
            root.failed = !ok;
            if (ok)
                root.message = out.text.trim().split("\n").pop() || (root.action === "uninstall" ? "Moved to the trash" : "Done");
            else
                root.message = errText || `Failed (exit code ${code})`;

            // The watcher picks new folders up too, this just makes it immediate
            if (ok && root.action !== "update")
                Plugins.reload();

            root.finished(root.action, root.target, ok);
        }
    }
}
