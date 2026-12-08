# BasicClips Auto-Tagger

Automatically files new [BasicClips](https://basicappleguy.com/basicclips) clips into folders and tags, using Claude to read each clip and decide where it belongs.

> Unofficial companion tool. Not affiliated with or endorsed by Basic Apple Guy.

## Why BasicClips

BasicClips, from [Basic Apple Guy](https://basicappleguy.com), is the nicest read-it-later app I have used on Apple platforms. It is free, with no account and no subscription. It runs on iPhone, iPad and Mac, syncs through your own iCloud, and collects nothing about you. Saving is effortless from the share sheet or the menu bar, and every link turns into a card that actually understands what it is: an article, a post, a product, a recipe. It is also simply lovely to look at, with a couple dozen themes and a level of polish that makes you want to keep your library tidy.

It also ships real Shortcuts actions, which is what makes this project possible.

## Why this exists

BasicClips makes saving so easy that I save a lot: hundreds of clips, most of them posts and links caught in passing. Saving takes one tap. Filing takes thought, and my Unsorted pile kept growing.

This tool does the filing. Once an hour it looks at whatever is in Unsorted, asks Claude to pick one folder and a few tags from a list you control, and applies them through BasicClips' own Shortcuts actions. You keep saving with one tap and the library stays organized.

## How it works

```
menu bar app (hourly, or Run Now)
  → run-shortcut.sh
      → autotag plan            classify every unsorted clip (cached), write one line per clip
      → Shortcut "Auto-Tag Clips"
            Show Unsorted Clips → match each clip to its line → Add Tag / Move to Folder
```

- **BasicClips stays in charge of its own data.** The script opens the BasicClips database read-only, and only to see what is unsorted. Every change is made by BasicClips itself through its Shortcuts actions, so iCloud sync to your other devices keeps working.
- **Unsorted is the queue.** Once a clip has a tag it leaves Unsorted and is never processed again. Everything the tool files also gets an `auto` tag, so you can review its work in one place.
- **Classifications are cached**, so retries and re-runs cost nothing.
- **Cost is small.** It uses Claude Haiku by default. Backfilling a few hundred clips cost me a few cents.

## Privacy

To classify a clip, its title, link, source, and up to 2,500 characters of its text and notes are sent to the Anthropic API under your own API key. Nothing else leaves your Mac, and nothing is sent anywhere by BasicClips itself. If you save things you would not want sent to an API, this tool is not for you.

## Requirements

- A Mac with Apple silicon running macOS 26 or later
- BasicClips, with the Shortcuts app
- Xcode Command Line Tools (`xcode-select --install`), for `python3` and `swiftc`
- An Anthropic API key

There are no Python packages to install; the script uses only the standard library.

## Install

1. **Clone the repo** somewhere permanent. The shortcut and the menu bar app both point at this folder.
   ```
   git clone https://github.com/welshofer/basicclips-autotag.git
   cd basicclips-autotag
   ```
2. **Store your API key** in the macOS Keychain. It is never written to a file in this folder.
   ```
   ./autotag set-key
   ```
3. **Make the tag list yours.** Edit `taxonomy.json`: the folders and tags, each with a one-line description that tells the classifier when to use it. The file in this repo is my own list and is only a starting point.
4. **Create those folders and tags in BasicClips**, including the `auto` tag. BasicClips' Shortcuts actions cannot create them, so they have to exist first. This command lists what is still missing:
   ```
   ./autotag status
   ```
5. **Try it without changing anything.** This classifies 15 random clips and prints the results:
   ```
   ./autotag test 15
   ```
6. **Build the shortcut.** Follow [SHORTCUT.md](SHORTCUT.md). It takes about ten minutes, once.
7. **Build the menu bar app.**
   ```
   menubar/build.sh
   ```
   This installs `BasicClips Autotag.app` into `~/Applications` and launches it. Give it **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access). macOS blocks one app from reading another app's data folder, and this is the only way to allow it. The app uses the access only to read the BasicClips database for its counts.
8. **Choose Run Now** from the menu bar icon. Approve the Shortcuts permission prompts with **Always Allow**, or later unattended runs will stall waiting for an answer.

## The menu bar app

- **Status:** how many clips are unsorted, the result of the last run, when the next one is due, and how many classifications are cached.
- **Warnings:** a missing API key, a missing shortcut, and tags or folders that do not exist yet in BasicClips. Click a missing name to copy it.
- **Commands:** Run Now, Prewarm, Run Every Hour, Open BasicClips, Open Log, Edit Tag List, Open Project Folder, Start at Login.
- **Tags the classifier wished it had:** topics that kept coming up with no matching tag, with counts. Useful for growing your list.

The app runs the hourly schedule itself, so leave **Start at Login** on. Rebuild with `menubar/build.sh` after editing `menubar/main.swift`.

## Commands

```
./autotag set-key     # save your Anthropic API key in the Keychain
./autotag status      # missing tags and folders, queue size, key status
./autotag test 15     # classify 15 random clips and print the results (changes nothing)
./autotag prewarm     # classify every unsorted clip ahead of time, in parallel
./autotag plan        # print the line-per-clip plan the shortcut reads
./run-shortcut.sh     # the same as Run Now
```

Set `AUTOTAG_MODEL` to use a different Claude model.

## Files

| File | What it is |
|---|---|
| `autotag` | The classifier (Python 3, standard library only) |
| `taxonomy.json` | Your folders and tags, with descriptions for the classifier |
| `SHORTCUT.md` | How to build the "Auto-Tag Clips" shortcut |
| `run-shortcut.sh` | Runs the shortcut and records the result |
| `menubar/` | The menu bar app |

State lives in `~/Library/Application Support/basicclips-autotag/`, and the log is `~/Library/Logs/basicclips-autotag.log`.

## Troubleshooting

- **The count never drops and the menu says "Running…" for minutes.** The shortcut is almost certainly waiting on a permission prompt, often hidden behind other windows. Answer it with **Always Allow**. Editing the shortcut can reset these permissions. To clear a stuck run: `pkill -f "shortcuts run"`.
- **Runs are skipped.** A file named `PAUSED` in the project folder pauses everything. Delete it to resume.
- **A clip stays in Unsorted.** It has no link for the shortcut to match on, or its classification failed. Check the log.
- **Tags are not applied.** A tag or folder is only applied if it exists in BasicClips with exactly the name used in `taxonomy.json`. Run `./autotag status`.

## Limitations

BasicClips' Shortcuts actions cannot yet create tags or folders, remove tags, or edit clip text, so the tool can only apply tags and folders that already exist. This was written against BasicClips 1.3. It reads the app's database layout directly to find unsorted clips, so a future BasicClips update could require changes here.

## Thanks

To Basic Apple Guy for making BasicClips, for giving it away, and for including Shortcuts support. If you find the app as useful as I do, he accepts [donations on his site](https://basicappleguy.com).

## License

[MIT](LICENSE). BasicClips itself belongs to Basic Apple Guy and is not covered by this license.
