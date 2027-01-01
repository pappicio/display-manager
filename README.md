# \## OpenCreator Display Manager

> **Disclaimer**
>
> This plugin is provided "as is", without warranty of any kind, express or implied. Whoever installs or uses it does so entirely at
> their own risk and under their own full responsibility. To the maximum extent permitted by law, the author accepts no
> liability of any kind for any damage, loss or injury, direct or indirect, to the printer, to prints, to property, to data or
> to people, arising from installing it, using it or not being able to use it. By installing it you accept these terms.

# 

# OpenCreator Display Manager manages HappyScreen, GrumpyScreen and HelixScreen on the FlashForge Creator 5.

# 

# It allows switching between the three interfaces using Klipper G-code macros.

# 

## Printer or SBC?

| Where | Plugin |
|---|---|
| **Creator 5** (this one, native C) | `oc-plugin install https://github.com/pappicio/display-manager` |
| **SBC** (Python, nothing stays in memory on the printer) | `oc-plugin install https://github.com/pappicio/oc-tunneled-display-manager` |

Only one of the two is installed. If an SBC is found this installer asks where, and with 256 MB of memory it proposes the SBC. In
tunneled mode use the one of the SBC. To move it there: `oc-plugin remove display-manager` here, then install the other one: the
screen that is on stays on.

# Screen Selection

# 

# The selected interface is controlled by:

# 

# /usr/data/opencreator/screen

# 

# \# Accepted values:

# 

# grumpy

# 

# helix

# 

# happy

# 

# Every switch is made by OpenCreator's own command, `oc-switchscreen happy|grumpy|helix` (HappyScreen is downloaded at its first use). The screens run under OpenCreator's startup scripts (40-grumpyscreen.sh, 41-helixscreen.sh, 42-happyscreen.sh), which this plugin no longer moves away: they stay on if the plugin is stopped or removed.

# 

# The file always names the screen that is on: it follows `oc-switchscreen` used by hand, and it goes back to the current screen when a switch is refused (a print is running, no network for the download, HelixScreen on a 256 MB printer in SoC mode).

# 

# The Display Manager monitors this file every second and switches the active interface whenever its contents change.

# 

# The installer creates this file with the screen that is on if it does not already exist. An existing valid selection is preserved.

# 

# Operating Modes

# 

# The operating mode (SoC or Tunneled) is detected when the Display Manager starts.

# 

# Moonraker addresses:

# 

# Mode

# 

# Moonraker address

# 

# SoC

# 

# 127.0.0.1:7125

# 

# Tunneled

# 

# RASPBERRY\_IP:7125

# 

# The manager automatically updates the Moonraker address in the respective screen configuration.

# 

# Configuration Files

# 

# GrumpyScreen

# 

# /usr/data/opencreator/klipper/config/grumpyscreen.cfg

# 

# HelixScreen

# 

# /usr/data/helixscreen/config/settings.json

# 

# HappyScreen

# 

# /usr/data/opencreator/klipper/config/happyscreen.cfg

# 

# Only the Moonraker address is modified. Other configuration settings are preserved.

# 

# Klipper Integration

# 

# The macros are in the plugin itself, and `oc-plugin` links them into the Klipper config:

# 

# config/display-manager.cfg

# 

# my-printer.cfg is not used. Until 1.5.3 the macros were there, between `# BEGIN display-manager` and `# END display-manager`: the update takes that block away, after a backup.

# 

# The obsolete oc-macros.cfg is deleted if present, and any \[include oc-macros.cfg] is removed from every .cfg (printer.cfg, printer.base.cfg, ...).

# 

# G-code Commands

# 

# That file contains three shell command definitions and three user-facing G-code macros.

# 

# Shell command definitions:

# 

# \[gcode\_shell\_command switch\_grumpy]

# command: sh -c "echo grumpy > /usr/data/opencreator/screen"

# timeout: 5.

# verbose: False

# 

# \[gcode\_shell\_command switch\_helix]

# command: sh -c "echo helix > /usr/data/opencreator/screen"

# timeout: 5.

# verbose: False

# 

# G-code macros:

# 

# \[gcode\_macro SCREEN\_GRUMPY]

# description: Switch to GrumpyScreen

# gcode:

# &#x20;   RUN\_SHELL\_COMMAND CMD=switch\_grumpy

# 

# \[gcode\_macro SCREEN\_HELIX]

# description: Switch to HelixScreen

# gcode:

# &#x20;   RUN\_SHELL\_COMMAND CMD=switch\_helix

# 

# How to Switch Screens

# 

# Run either command from the Klipper console:

# 

# SCREEN\_GRUMPY – switches to GrumpyScreen.

# 

# SCREEN\_HELIX – switches to HelixScreen.

# 

# SCREEN\_HAPPY – switches to HappyScreen.

# 

# You can also assign these macros to buttons in your preferred interface.

# 

# The switch is handled automatically by the Display Manager. No manual restart is required.

# 

# Log Files

# 

# The Display Manager and screen applications write their logs to:

# 

# Component

# 

# Log file

# 

# Display Manager

# 

# /tmp/oc-display-manager.log

# 

# GrumpyScreen

# 

# /tmp/grumpyscreen.log

# 

# HelixScreen

# 

# /tmp/helixscreen.log

# 

# HelixScreen Launcher

# 

# /tmp/helixscreen-launcher.log

# 

# HappyScreen

# 

# /tmp/happyscreen.log

# 

# Requirements

# 

# Script Runner must be installed before installing Display Manager.

# 

# An OpenCreator version whose oc-switchscreen supports HappyScreen.

# 

# Klipper must support the gcode\_shell\_command extension.





## Build (supervisor in C)

The resident supervisor is C (src/display_manager_supervisor.c, libc only):

    make CROSS_COMPILE=/path/to/mips-xburst2-linux-gnu-

This produces scripts/display-manager-supervisor. scripts/display-manager-supervisor.sh is only a loader that execs it.

## What it installs or checks

The OpenCreator plugins work together, so installing or updating any of them checks that these are present on both
machines, and installs the missing ones:

| Machine | Plugin | What it is for |
|---|---|---|
| Creator 5 (SoC) | [api-server](https://github.com/pappicio/api-server) | dashboard of the Creator, SoC / tunneled switch, sync with the SBC |
| SBC | [oc-plugin manager for SBC](https://github.com/pappicio/oc-plugin-manager-for-SBC-) | `oc-plugin` on the SBC: installs and starts its plugins |
| SBC | [oc-tunneled-mode-monitor](https://github.com/pappicio/oc-tunneled-mode-monitor) | dashboard of the SBC, SoC / tunneled switch, sync with the Creator |

The two machines find each other with OpenCreator's own link ([oc-plugin link](https://opencreatorcfw.github.io/cfw/rpi-klipper/link/)): mDNS is not needed any more. The plugins opencreator-mdns and oc-tunneled-mdns are removed when all the plugins on both machines are up to date.

For itself, this plugin also installs or checks:

- the screens and `oc-switchscreen` of OpenCreator, and its macros, in `config/display-manager.cfg`

- **At install** it asks if an SBC is connected. If yes, it asks IP address (suggested when the two are linked), user `[pi]`,
  SSH port `[22]` and password. Without an SBC, only the Creator side is installed.
- What is already there is updated only when its repository has a newer version; its settings stay. The password goes to `ssh` only and is not stored.
- **An update** asks for the other machine only if something is missing there or too old.
- If the other machine is off or the password is wrong, this plugin is installed all the same.
- During a print nothing of this is installed. To run the check later, from the plugin folder: `sh scripts/oc-peer.sh`
- **Uninstalling** removes only this plugin, never the ones in the table.
