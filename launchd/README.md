# launchd plists

## Install

    cp launchd/asonas.activities.github.plist ~/Library/LaunchAgents/
    cp launchd/asonas.activities.claude.plist ~/Library/LaunchAgents/
    cp launchd/asonas.activities.browser.plist ~/Library/LaunchAgents/
    launchctl load ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl load ~/Library/LaunchAgents/asonas.activities.claude.plist
    launchctl load ~/Library/LaunchAgents/asonas.activities.browser.plist

## Trigger a run manually

    launchctl start asonas.activities.github
    launchctl start asonas.activities.claude
    launchctl start asonas.activities.browser

## Uninstall

    launchctl unload ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl unload ~/Library/LaunchAgents/asonas.activities.claude.plist
    launchctl unload ~/Library/LaunchAgents/asonas.activities.browser.plist
    rm ~/Library/LaunchAgents/asonas.activities.{github,claude,browser}.plist

## Logs

    tail -f .state/launchd-github.log .state/launchd-github.err
    tail -f .state/launchd-claude.log .state/launchd-claude.err
    tail -f .state/launchd-browser.log .state/launchd-browser.err

## Intervals

| Job | Interval |
|---|---|
| github | 15 min |
| claude | 30 min |
| browser | 60 min |
