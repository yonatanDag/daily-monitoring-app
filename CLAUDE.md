# המשימות: iPhone tasks app with widgets

A personal weekly task app for one person. SwiftUI and WidgetKit, Hebrew, right to left.
Target phone: iPhone 12 Pro Max (428 x 926 pt), iOS 26.6.2. The person's computer runs Windows, so there is no local Mac.
Answer the person in the language they write in. The app's own text is Hebrew.

## Where things stand

- Milestones 0 to 3 are built. The person tested the builds up to 28 on the phone: sharing data between app and widget, ticking, swiping, reminders, the large widget, Edit Widget, pasting a list, backup and restore and the message for an agent all work. Their real tasks are in the app since build 12, so never risk the saved data.
- Installing: free Apple account. AltStore Classic until build 23. Its login to Apple stopped working in December 2026, so build 27 was installed over it with iloader on Windows ("Import IPA", phone on a cable), and the tasks stayed. The app must be renewed every 7 days, now by installing again the same way with the same Apple account. 
- Todoist sync was planned as milestone 4 and dropped. It came back in December 2026 because the person's agent works with Todoist: build 26 has stage A, a copy one way, and build 29 has stage B, changes back into the app, which the person approved on 30 December 2026 (see "Todoist"). Without Todoist: paste many tasks as text, back up to a file, and copy a task as a message for an agent.
- One change at a time. Each one ends with an installable build and a short list of what to try on the phone. Write that list in Hebrew, with the exact labels of the app.

**The private repository.** The pictures of the design and the personal details are not here. They are in the private repository `private-daily-monitoring-app`: `design/screens/` (the target for looks), `reference/` and `memory/` (what earlier sessions learned; read `memory/MEMORY.md` first). On the person's computer `design/` and `reference/` are also inside this folder. A cloud session can attach it by itself when the person chose only this repository. If it is not reachable, say so and do not guess what is in it.

If a picture and this file disagree, the picture wins for looks and this file wins for behavior.

## Builds

- There is no Mac at hand, so only the build on GitHub compiles the screens. Every push to `main` runs `.github/workflows/build.yml`: the job `test` (unit tests, screenshots) and the job `ipa` (the app for the phone, artifact `Tasks-build<number>`). Both take 15 to 45 minutes on Intel Macs, because arm runners were often not available. Commits that only change `.md` files do not build.
- Raise `CURRENT_PROJECT_VERSION` in `project.yml` for every build that the person will install.
- Unsigned builds carry no entitlements by themselves, so `scripts/package-ipa.sh` signs ad hoc with the App Group. AltStore changes the group's name, so `Shared/AppGroup.swift` reads the group that was really granted.
- `CFBundleDisplayName` stays in English letters: AltStore sends it to Apple, which refuses Hebrew. The Hebrew name comes from `he.lproj/InfoPlist.strings`.
- Do not change the bundle or group identifiers. A free account allows 10 app IDs in 7 days, and a new group loses the saved tasks.
- Without a login the GitHub API allows 60 requests an hour. Do not check a build more often than every 4 minutes.

## Repository rules

- The repository is **public**. The person chose this because standard GitHub runners are then free without limit. Everything committed, every build log and every uploaded build can be seen by others.
- `design/` and `reference/` hold the person's real tasks and lists. They are in `.gitignore` here and belong only in the private repository. Never force-add them, and never copy their contents into code, tests, previews, commit messages or logs.
- Use invented tasks and lists in tests, previews and screenshots. Real tasks are typed or pasted on the phone, never in code.
- Never commit a token, an Apple account, a signing file or a device identifier. The app needs none of them to build.
- Before the first push, and before each later one, look at `git status` and the full diff for personal data. Check that the commit email is GitHub's private "noreply" address.
- The app icon is the one file that was copied out of `design/`, with the person's approval.

## Structure

- `App/` screens, one file for each. `AppModel` is the only way for a screen to change the tasks. `Parts.swift` and `SheetParts.swift` hold what several screens use.
- `Widget/` widgets and their settings. `WidgetViews/` the views and the intents that both targets use.
- `Shared/` model, storage, rules and text parsing, without screens. `Actions.swift` has every change with a rule behind it.
- Widget and app use the same code in `Shared/` for "which tasks are in this week" (`WeekPlan`). Do not write that rule twice.

**Conventions.**
- One subject in a file, and the file is named after it. A part that a second screen needs moves to `Parts.swift` instead of being copied.
- 4 spaces, lines up to about 150 characters, no `;`. Names of the Todoist API keep their form (`temp_id`), because they are sent as they are.
- Comments are short, in simple English, and say why. Text for the person is Hebrew.
- A new saved field is optional, and the version of the file stays 1, so older files and backups still open.
- `today` is always passed in, never read inside a rule, so tests can choose the day.
- `scripts/test-linux.sh` runs the tests of `Shared` on Linux with Docker, in about a minute. Run it before every push. It does not compile the screens.

## Behavior

**Week.** Sunday to Saturday. A task has a day, or a week with no day ("השבוע"), or neither.
- An open task from an earlier day shows under "היום". An open task from an earlier week moves to the current week. Nothing is shown as a failure.
- A day's ring is the share of that day's tasks that are done. Tapping a day shows only that day.
- The round toggle at the top switches between by day and by list, and is remembered.

**Done.** Tapping the circle ticks at once, with a light haptic and an undo. A repeating task moves to its next date.
A repeating task counts each date for itself (build 30, `Shared/PassedDays.swift`). When a new date comes the task goes on to it (`roll`), and the earlier one goes into `missed`:
- Yesterday's shows in "היום" with "מאתמול" until the next midnight, and is not counted there. Older ones, up to 7 days back, show when their day is tapped in the strip. Such a row can only be ticked.
- A tick is recorded on the date it was for, and leaves today and the next date alone. Undoing a passed day opens only that day. A weekly task stays in "היום" until it is ticked or its next date comes.
- The widgets and the Lock Screen show only the current date (the person chose this). "בוצע" on yesterday's reminder counts for yesterday.
- Todoist has one date for a task, so passed days are ticked only on the phone. A tick there counts for the date that Todoist showed.
Swipe a row to tick it, or to move it to tomorrow.

**Quick add.** Text is read as it is typed: "להתקשר לרופא מחר ב-10:00" gives a title, a day and a time. Words to know: היום, מחר, מחרתיים, ביום ראשון to ביום שישי, בשבת, השבוע, בשבוע הבא, and a time after ב. The detected part turns blue, and the chip under it shows the result, so a wrong guess is easy to fix.

**Widgets.** The size decides how much is shown:

| Size | Shows |
|---|---|
| Small | Date, how many are left, the next task |
| Medium | Date, progress, 4 tasks |
| Large | "השבוע" or "המשימות שלי", how many are left, 8 tasks |
| Lock Screen | Ring with the number left, next task, one line of text |

- The circle marks a task done without opening the app (App Intents button). **Anywhere else opens our app**, on that task if a task was tapped. Never a browser. This is a firm request.
- Settings in Edit Widget: what to show (automatic, today, what I chose), list, order. Two widgets can show different things.
- The large one has a + that opens the sheet for a new task (`hamesimot://add`).
- "What I chose" is the task picker in the app, and the "להציג בווידג'ט" switch in a task. A done task leaves, and the next chosen one moves up.
- Automatic shows every open task of now: this week's, and those without a day. The most important come first, and each row shows its importance. The person asked that the widget is full as long as there are tasks.
- The person wants to read the whole name of a task: small text on two lines, in the rows and on the Lock Screen.
- Fewer tasks than rows: keep the row height and leave the rest empty. None: "הכול בוצע". "What I chose" with nothing chosen says so.
- Reload the widget's timeline after each change in the app, and add an entry at midnight.

**Lock Screen across the whole width.** A widget there is at most half as wide as the screen, so "משימות במסך הנעילה" in the settings starts a Live Activity (`LockScreen`) with 4 tasks that can be ticked. iOS ends it after 8 hours. Opening the app starts it again. "להציג לבד כל בוקר" plans the next morning with ActivityKit (iOS 26), and each opening plans it anew. An automation in Shortcuts was tried in build 17 and dropped: the app did not appear there. A tick in a Home Screen widget does not reach it until the app opens.

**Look.** "מראה" in the settings, apart for the app (as the iPhone, light, dark) and for the Home Screen widgets (as the iPhone, light, "כחול לילה", "שחור"). The person wants a light app with dark widgets, and did not like the gray dark widget.

**Importance.** 1 to 5, and 5 is the most important. The person's choice is saved. What counts is computed (`importance(on:)`): it rises by 1 from two days before the day, and by 2 on the day and after it, up to 5. Since build 15 every new task must have a choice. An older task without one counts as 3 and shows "?", and cannot be saved before one is chosen. The widget sorts by it unless Edit Widget says otherwise. In the app the order stays by day and time, then importance. A list can be sorted by date, by importance or by hand ("הסדר שלי", a sheet with drag handles). "הכול" in "רשימות" shows the open tasks of all lists, the most important first unless another order is chosen. There is one order by hand for all lists (`listOrder`), and each list shows its own part of it. An open task without a date and with a choice of 4 or 5 shows in the current week too ("חשוב, בלי תאריך").

**Waiting for an answer.** `Waiting`, "מחכה לתשובה" (build 27): the person did their part and someone else has to answer. Set with the switch in a task or with a long press on a row. "ממי" and a day to check are optional.
- Such a task leaves the days, the lists, the counts, the rings and the Lock Screen (`isAway(on:)`). It is in its own screen, which opens from a row in "השבוע" and in "רשימות". Search, export, backup and Todoist keep it.
- In the automatic Home Screen widget (medium and large, build 28) each one has a row with an hourglass, after the tasks of importance 4 and 5 and before 3 and less. It takes empty rows and those of 3 and less, never one of 4 or 5 (`WidgetContent.rows`). The importance is the one on the row, so a near day counts. In the order by date or by list these rows come last. They do not count in what is left. The other modes only say how many wait, in a free place.
- On the day to check it comes back to today with "לבדוק אם ענו", and counts again. "מחר" then moves only the check.
- "ענו לי" makes it regular, on the day it had. "עוד לא ענו" asks for a new day to check. "פניתי שוב" starts the count again and keeps the first day. "בוצע" on a repeating task removes the mark.
- After 7 days (can be changed) it is orange and first. A day to check counts instead of that.
- Its own reminder is quiet until "ענו לי". One notification a day (10:00, can be changed) names everything that waits, and on a day to check it is the same notification, never two. 14 days are planned ahead, each with its own numbers, so `Reminders` gives the tasks fewer of the 64 places.
- The new fields are optional and the version of the file stays 1. Never write the number of days to Todoist, or it is sent anew every day.
- "הודעה לבדיקה" (`AgentMessage.check`), for one task or all: asks an agent to look for the answer first, to prepare the next request without sending it, and to return lines that the app reads. The regular message says who and since when too.
- A pasted line can end with "מחכה לתשובה מהבנק לבדוק ב-10.1" (`WaitingLine`). "מחכה לבנק" gives "בנק". On a task that is there already it keeps the first day.

**Reminders.** A task with a time notifies at that time. A task with a day and no time does not, unless the person turns on the regular time in settings. Ask for permission at the first reminder, not at launch. A long press on a reminder offers "בוצע", "עוד שעה" (comes again, the task keeps its time) and "מחר".

**Paste a list.** Settings, "הוספת כמה משימות", or the link in the sheet of +. One task on each line, `name:` starts a list, and days and times are read as in quick add. "חשיבות 4" sets the importance. A line with the name of an open task updates that task and adds nothing. A preview shows before anything is added.

**Backup.** Settings, "גיבוי". The tasks are saved only on the phone, so a file is the only copy. A restore replaces everything, asks first and can be undone.

"גיבוי אוטומטי" (`AutoBackup`) saves into a folder that the person chose once, at each opening of a new day and when leaving after a change. One file for each day of use, and only the last three stay (the person asked for three). A card on the week screen asks for a backup after 7 days without one.

**Renewal.** `Renewal`. The person renews by hand, at home, and does not want a daily automation. Since build 27 that is a new installation of the last file with iloader, with a cable. The end is the later of the date in `embedded.mobileprovision`, which a new installation renews, and 7 days after a renewal that was recorded with "כבר חידשתי". Until build 28 "חידוש עכשיו" ran the shortcut of AltStore. It was removed in build 29, and `hamesimot://renewed` from that shortcut now only opens the settings, because it does not renew this copy. A notification comes at 19:00 on each of the last three days. The Lock Screen circle "ימים עד החידוש" (`RenewalWidget`, build 24) shows the days left, and a tap opens the settings. The app writes the last day into the App Group for it (`Renewal.share`). Renewing without the computer is not possible now: Apple removed LocalDevVPN in December 2026.

**Help.** "איך משתמשים" in the settings is one short page. Three tips show one after the other at the first use. The person wants help short and inside the app, not a long page.

**Search.** In "רשימות", by name, notes, steps and list.

**Export.** "רשימות", "ייצוא כל המשימות": all open tasks as a clear text (`TasksText`), by list and numbered, with every detail a task has. It is shown first, and can be copied or shared, to paste into a chat. It has no instructions for the reader, unlike the message for an agent.

**Todoist.** Settings, "סנכרון עם Todoist". Off until the person pastes the key of their account. The open tasks are kept alike in a project of its own ("המשימות מהאייפון"), so that an agent can read and change them.
- **Taking changes** (`Shared/TodoistReading.swift`, build 29): at opening, with "סנכרון עכשיו", and in the background when iOS allows it (`BackgroundRefresh`). Three states are compared: what both sides had last, Todoist, and the phone. A detail that changed only in Todoist is taken. In the same detail the phone wins.
- **What asks first** ("מה השתנה מבחוץ"): everything in the first reading and after restoring a backup, a deletion always, more than 10 changes at once, a repeating task that was finished for a date that did not come yet, and a new task with the name of an open one. Until the person decides, nothing is sent for that task. "לא" makes Todoist like the phone again.
- Each change that came in is written down (the last 50) and can be undone. What the person changed since then stays. All tasks from before the first reading are in `Tasks before Todoist.json`, which the screen can share.
- A finished task is not in Todoist's list of the project, so each one that is missing is asked for by its id: finished, or gone.
- Steps go only from the phone to Todoist. Labels that others add there stay.
- New fields in `TodoistCopy` must be optional. If its file cannot be read, tasks that were finished in Todoist would be copied again.
- `Shared/TodoistCopy.swift` decides what to send and is tested. `App/TodoistSync.swift` sends it: at opening, a few seconds after a change, and when leaving.
- What was sent is kept in `todoist-copy.json`, apart from the tasks and the backups. Only the difference is sent, so what others write in Todoist stays. When an answer was lost, Todoist is read first and copies are found by name, so nothing is copied twice.
- Nothing is sent when the shared folder is missing or there are no tasks at all: then the tasks are lost and not deleted, and the copy must stay.
- The key opens the whole Todoist account. It is only in the Keychain: never in a file, a backup, a log or the repository.
- A list is a section, a step is a subtask, a week is its Saturday with the label `במהלך_השבוע`. Importance is a label (`חשיבות_4`) and a priority. A repeat is only a label, and the date is the next one. A task that waits stays open, with the label `מחכה_לתשובה`, a line in the description, and the day to check as its date.

**Message for an agent.** A task, or all open tasks of a list (three dots), can be copied as a message. It gives the date, asks the agent to do the work and not only explain, asks the agent to get approval before sending, paying, booking or deleting, and to return what is left in the form that "הוספת כמה משימות" reads.

## Look

System font. Use Dynamic Type text styles. The pictures use Heebo only because the system font was not available for drawing.

| Token | Light | Dark |
|---|---|---|
| Background | `#F2F2F7` | `#000000` |
| Card | `#FFFFFF` | `#1C1C1E` (`#2C2C2E` on a sheet) |
| Text | `#000000` | `#FFFFFF` |
| Second text | `#63636A` | `#A1A1A8` |
| Line | `#E6E6EB` | `#38383A` |
| Control fill | `#E4E4EA` | `#3A3A3D` |
| Ring track | `#DCDCE3` | `#3A3A3D` |
| Accent | `#0B66E4` | `#4AA3FF` |
| Text on accent | `#FFFFFF` | `#00182F` |
| Delete | `#C4281C` | `#FF7A70` |

Seven list colors, light and dark pairs:
`#0B66E4`/`#4AA3FF`, `#1F7A38`/`#4CC26A`, `#0F766E`/`#3DBFB3`, `#C2410C`/`#FF8A4C`, `#B4236A`/`#FF6FA8`, `#8A5A00`/`#D9A53A`, `#5B5B66`/`#A6A6B0`.

- Side margin 20. Card radius 22. Sheet radius 34. Rows 54 high, 48 in the by-list view. Circles 26 in the app and 24 in widgets.
- Title 38 heavy. Section title 20 bold. Row 17 medium. Second text 14 to 15.
- Tap targets at least 44 x 44. In widgets a row is 35 to 39 high, so make the whole start of the row tappable for the circle.
- Prefer system parts: sheets, lists, swipe actions, haptics, spring animations. Bottom controls use the system glass material.
- App icon: square, since iOS cuts the corners.

## Right to left

- Set the development language to Hebrew, so the app and the widget lay out right to left whatever the phone's language. Use leading and trailing, never left and right.
- Titles mix Hebrew, English and numbers ("לקרוא את ה-README עד 10:00"). Test wrapping, the ellipsis and punctuation with such titles.
- Days run from right to left, Sunday at the right.

## Checks

- Unit tests: week edges (Saturday night to Sunday, new year, clock changes), tasks moving to the next week, repeats, reading text, pasted lists, reminders, backup.
- The last screenshots are on the branch `screenshots`, which every build replaces. Fetch it to look at them, and never merge it.
- Simulator screenshots in the build, light and dark, at 428 x 926, made with invented tasks. Compare them with `design/screens/`, not in the build. 
- Accessibility: labels on every circle, large text sizes, contrast.
- On the phone, by the person: tick in the widget and in the app, a reminder on time, a backup and its restore, and no lost task after re-signing on day 7.

## Skills for this project

```
/plugin marketplace add dpearson2699/swift-ios-skills
/plugin install swiftui-skills@swift-ios-skills
/plugin install ios-app-framework-skills@swift-ios-skills
```

`widgetkit` and `app-intents` are in the second bundle. `apple-design` from emilkowalski/skills is written for the web: use its ideas on motion and feedback, not its code.
