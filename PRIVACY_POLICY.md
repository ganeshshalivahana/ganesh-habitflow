# HabitFlow Privacy Policy

_Last updated: 2026-12-11_

> Publishing note: host this file at a public URL (e.g. GitHub Pages / your
> website) and use that URL in the Play Console privacy-policy field and in
> the Data safety form. Add the developer contact email below before hosting.

Developer contact: _TODO — add before publishing_

## Summary

- Habits, tasks, journal notes and settings are stored **on your device**
  in the app's private storage by default.
- HabitFlow has **no accounts**, no analytics, no advertising trackers and
  no sale or sharing of personal data.
- Cloud sync is **off** unless you configure it yourself (below).

## Data stored locally

Habit/task/journal/insight data, preferences (theme, text size, reminders)
and streak/XP progress are saved in the app's local storage on your phone.
This data is not transmitted anywhere unless you enable an optional feature
below that sends it.

## Optional features you control

### Supabase cloud sync (off by default)

If you enter your own Supabase project URL, anon key and a private Sync
Vault ID in Settings, your HabitFlow state is sent to **your** Supabase
project so it can sync across your devices. That means your data is stored
in your Supabase project under your control; anyone with the project URL,
anon key **and** vault ID can access that single vault row, so choose a
vault ID nobody can guess and restrict the row with Row Level Security
(the recommended SQL is shown in Settings).

On Android, the anon key is stored only in Keystore-backed secure storage
on this device. It is never included in JSON backups/exports or in the
local state file.

### Todoist import (off by default)

If you paste a Todoist API token, it is used only to fetch your projects
and tasks from Todoist's API. On Android it is stored in the same
Keystore-backed secure storage on this device.

### Voice dictation (off by default)

If you tap "Voice Dictate" in Journal, the app requests microphone
permission and sends that recording to your device's built-in
speech-recognition service to convert it to text, which is then inserted
into your journal entry on-device. HabitFlow does not store or transmit
the audio itself; the speech service processes it under its own policy.

### Notifications

Reminder times for habits are provided to Android's notification system so
a reminder can fire at the scheduled time even with the app closed. The
notification permission is requested only if you turn reminders on in
Settings, and can be revoked in Android Settings at any time.

## Backups and deletion

- JSON/PDF exports are generated on-device from your data when you tap export.
- Settings → "Restore Default Demo Data" erases local data and restores demo
  data; if cloud sync is on, the restored state overwrites your cloud copy.
- Uninstalling the app deletes its local data. Copies in your own Supabase
  project or Todoist remain under your control there until you delete them.

## Permissions

- **Internet** — used only for the optional Supabase sync and Todoist import.
- **Notifications** — used only if you enable habit reminders.
- **Microphone** — requested only if you tap "Voice Dictate" in Journal.
  That recording is sent to your device's speech-recognition service to
  produce text; HabitFlow does not store the audio.
- No other permissions are requested (no location, contacts, camera or
  advertising ID).

## Children

HabitFlow is a personal productivity app for a general audience; it does not
knowingly collect personal information from children.

## Changes

Material changes to this policy will be reflected here with a new date.
