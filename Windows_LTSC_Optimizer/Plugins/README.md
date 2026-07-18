# Optimizer plugins

Plugins extend the framework without editing `Optimize.ps1` or the shared modules. Each plugin is a local folder containing a `plugin.json` manifest and an entry script.

The loader validates the manifest shape and prevents parent-directory entry paths, then executes the declared entry function. A plugin runs with the same privileges as the optimizer, so install only code you trust. Built-in plugins are read-only assessments; they do not change application or driver settings.

Required manifest fields: `Id`, `Version`, `EntryScript`, and `EntryPoint`. Optional fields: `DisplayName`, `Enabled`, and `SupportedProfiles`.
