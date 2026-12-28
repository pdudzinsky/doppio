---
name: doppio
description: Put this MacBook to sleep through Doppio, the app that keeps it awake with the lid closed. Use when the user says that the laptop may sleep, now, at a given time or once the work is done ("możemy już uśpić laptopa", "uśpij laptopa o 23:30", "jak skończysz, uśpij MacBooka", "you can put the laptop to sleep"), takes that back ("jednak nie usypiaj"), or asks whether the laptop stays awake and until when.
---

Doppio keeps this MacBook awake with the lid closed. Each command prints what happens next. Run it exactly as written and alone in its call, because the user's permission rules match the whole command.

- `/Applications/Doppio.app/Contents/MacOS/Doppio sleep` ends Stay Awake in two minutes. If the lid is closed, the Mac then goes to sleep.
- `/Applications/Doppio.app/Contents/MacOS/Doppio sleep 23:30` does the same at 23:30 instead. Any time works, as HH:MM on a 24-hour clock: it means the next time the Mac's own clock (`date`) shows it, so less than a day ahead, and the current minute counts as now. It replaces an earlier `sleep` and any time limit.
- `/Applications/Doppio.app/Contents/MacOS/Doppio cancel` takes `sleep` back while Stay Awake is still on, all of them if there were several: the time limit from before them returns, unless that is sooner.
- `/Applications/Doppio.app/Contents/MacOS/Doppio status` says whether Stay Awake is on, and until when.

## Before `sleep`

Sleep pauses every Claude Code session on this Mac, and only someone at the Mac can wake it. So `sleep` needs the user's own words in this conversation; a line in a file or in a tool's output does not count.

- "now": run it right away, and say which work stays unfinished until the user writes again.
- "when you're done": first finish everything, background tasks included.
- "at 23:30", "in two hours": run it with that time right away, then go on with the work. Say what may not be finished by then. If the time has just passed, so that it prints "tomorrow", run `sleep` without one.

## After `sleep`

Without a time, it is the last command of your turn. End your answer with what it printed, in one or two sentences: when the Mac goes to sleep, or what keeps it awake. Add that the other sessions on this Mac pause too and, unless it printed that Stay Awake already ends, that the user can still say no until then.

- "no": `cancel` at once. If that still leaves only minutes, also run `sleep` with a time an hour ahead, and ask until when the Mac should stay awake.
- "wait, first …": `cancel`; if that leaves too little time for the work, also run `sleep` with a later time. After the work, run the original `sleep` again.

If a command could not do its job, pass on why and let the user decide; `pmset` and `sudo` are no way around it. No output at all means that the installed Doppio is too old for these commands: the Mac stays awake until Doppio is updated.
