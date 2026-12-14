# 2026-12-14 08:29 Team A (team-2): Check for updates in the dev menu

Requirements: DEV-8, PLT-1, MP-2. Decision record 0009 is unchanged.

## Why

The owner's headset was on d8b8f19 and showed no Update entry after a clean
start, while the same request from the cloud found 75afe1f. Since #763 the
menu tap opens the dev menu, so nothing on the headset asks for a check, and a
start-up check that fails shows nothing. The owner asked for a "Check for
updates" option that also says why a check failed.

## What changed

- A Check for updates entry on the dev menu's top list (`DevMenuCheckUpdate`).
  Choosing it sends the same request as the start-up check and keeps the menu
  open. The row shows the answer after its label: "checking...", "up to date
  (commit)", or "failed, <why>". The start-up check's answer shows there too.
- Once a build waits, the Update entry takes the row's place, so the top list
  stays within `max_rows_visible` (#1301).
- A failed request now names its cause in words, for example "no network or
  DNS" or "the secure connection failed (TLS; check the headset's clock)",
  with the HTTP result number kept.
- It shows only in builds that may check (`UpdateWiring.may_check`).

## Tests

`test_update_check_now.gd` covers a found build, up to date, failures by
cause and by HTTP code, a check already out, the start-up answer on the row,
a build that may not check, and the row giving way to Update. Dev menu tests
updated for the new entry.

## Next

The owner also asked that the dev menu and the update notice follow his view
instead of the base seat. That is a separate team-2 PR.
