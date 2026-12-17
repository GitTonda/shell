pragma Singleton

import Caelestia.Plugins

PluginsBase {
    function entryPoints(type: int): list<pluginEntryPoint> {
        // Read the revision in a way the compiler cannot discard as a dead statement, so callers'
        // bindings depend on it and re-evaluate when plugins are enabled, disabled or reloaded.
        return entryPointsRevision >= 0 ? __entryPoints(type) : [];
    }
}
