# launchd plists

## Install

    cp launchd/asonas.activities.github.plist ~/Library/LaunchAgents/
    cp launchd/asonas.activities.claude.plist ~/Library/LaunchAgents/
    launchctl load ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl load ~/Library/LaunchAgents/asonas.activities.claude.plist

## Trigger a run manually

    launchctl start asonas.activities.github
    launchctl start asonas.activities.claude

## Uninstall

    launchctl unload ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl unload ~/Library/LaunchAgents/asonas.activities.claude.plist
    rm ~/Library/LaunchAgents/asonas.activities.{github,claude}.plist

## Logs

    tail -f .state/launchd-github.log .state/launchd-github.err
    tail -f .state/launchd-claude.log .state/launchd-claude.err
