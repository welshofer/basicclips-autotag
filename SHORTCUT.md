# Building the "Auto-Tag Clips" shortcut (Mac, about 10 minutes, once)

Name it exactly **Auto-Tag Clips**. The hourly job looks for that name.

One-time setup:

- **Shortcuts → Settings → Advanced → Allow Running Scripts**: on.
- **Create your tags and folders in BasicClips first.** BasicClips' Shortcuts actions cannot create them. Run `./autotag status` to see what is missing.

## How it fits together

`autotag plan` prints one line for every unsorted clip:

```
<<https://example.com/some-link>>#claude#agents#auto#@AI@
```

The shortcut finds the line for each clip by its link, then applies every tag whose name appears between `#` marks and the folder whose name appears between `@` marks. No clip content is passed from Shortcuts into the shell.

## Actions

The BasicClips actions are in the action library under **Apps → BasicClips**. Replace `/path/to/basicclips-autotag` with the folder you cloned into.

1. **Show Unsorted Clips** (Show When Run: off)
2. **Show My Tags** (Show When Run: off)
3. **Show My Folders** (Show When Run: off)
4. **Run Shell Script**
   - Script: `/path/to/basicclips-autotag/autotag plan`
   - Shell: `zsh` · Input: leave empty · Pass Input: to stdin
5. **Repeat with Each** item in `Unsorted Clips` (the output of step 1)
   1. **Set Variable** `Clip` to `Repeat Item`
   2. **Text**. Type the following, inserting `[Link]` as a magic variable: pick `Repeat Item`, tap it, and choose its **Link** property.
      ```
      \Q<<[Link]>>\E.*
      ```
   3. **Match Text**: match `Text` (step 5.2) in `Shell Script Result` (step 4)
   4. **Repeat with Each** item in `My Tags` (the output of step 2)
      1. **If** `Matches` **contains** `#[Name]#`
         (type `#`, insert the **Name** property of `Repeat Item 2`, then type `#`)
         1. **Add Tag to Clip**: Tag = `Repeat Item 2`, Clip = `Clip`
      2. **End If**
   5. **End Repeat**
   6. **Repeat with Each** item in `My Folders` (the output of step 3)
      1. **If** `Matches` **contains** `@[Name]@`
         (again the **Name** property of `Repeat Item 2`)
         1. **Move Clip to Folder**: Clip = `Clip`, Folder = `Repeat Item 2`
      2. **End If**
   7. **End Repeat**
6. **End Repeat**
7. **Nothing**, then **Stop and Output** `Nothing` (if there's nowhere to output: Do Nothing). This keeps the shortcut from printing its last result into the log.

Two details that are easy to get wrong:

- In both **If** actions, `Name` must belong to **Repeat Item 2** (the tag or folder), not **Repeat Item** (the clip). Click the token to check which variable it belongs to.
- Keep **Run Shell Script** above the outer Repeat, so the plan is built once per run and not once per clip.

## How it behaves

- Only tags and folders that both exist in BasicClips and appear on the clip's line are applied.
- A clip that gets at least one tag leaves Unsorted, so it is never processed twice. The `auto` tag marks everything the machine filed.
- A clip with no link, or whose classification failed, has no line in the plan. It stays in Unsorted and is retried on the next run. Results are cached, so retries are free.
- The first run asks for permission to use BasicClips and to run scripts. Click **Always Allow**, otherwise unattended runs will stall waiting for the prompt. Editing the shortcut later can bring these prompts back; run it once with the Play button in the editor to answer them.

## Running it

- By hand: run the shortcut, or `shortcuts run "Auto-Tag Clips"`.
- Hourly: the menu bar app runs it every hour while it is running (toggle **Run Every Hour** in its menu).
- Log: `~/Library/Logs/basicclips-autotag.log`
