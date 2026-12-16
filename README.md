# mindprobe-upload

Upload a [JATOS](https://www.jatos.org) study's files to
[MindProbe](https://jatos.mindprobe.eu) (or any JATOS server), sending only the
files that are new or changed since your last upload.

Why: MindProbe won't import a large study at all ("413 Request Entity Too
Large"), so a study with videos can't go up in one piece. And once a study is
there, the JATOS website has no button for replacing a single file, and you
can't reach the server's folders. Importing the study again would replace the
whole assets folder, deleting the videos and other files uploaded separately.
What remains is the JATOS API, one file per request.

So: import a small copy of the study without the videos, then upload the
videos and every later change with this plugin. It uses the API, and works out
for you which files need sending by remembering what it has already uploaded.

It comes as a Claude Code plugin, so you can just ask Claude "upload my changes
to MindProbe". The script also works on its own in a terminal.

## Install (Claude Code)

In Claude Code, type:

```
/plugin marketplace add itayravhon/mindprobe-upload
```

```
/plugin install mindprobe-upload@mindprobe-upload
```

To get a newer version later: `/plugin marketplace update mindprobe-upload`.

Needs `bash`, `curl` and `shasum` or `sha1sum`, which macOS and Linux already
have. On Windows it runs in Git Bash (installed with Git for Windows, which
Claude Code needs anyway); see "On Windows" below. Tested on macOS, and on
Windows 11 in Git Bash against a local test server.

## Your API token

Uploading needs a JATOS API token. On MindProbe: click your name at the top
right > **API tokens** > create one. Then, in the terminal where you will
upload:

```bash
export JATOS_TOKEN='paste-your-token-here'
```

In PowerShell on Windows, it is this instead:

```powershell
$env:JATOS_TOKEN = 'paste-your-token-here'
```

Keep the token to yourself: never put it in a file, a repository or a chat with
Claude. Claude is told never to ask for it, so **you run the upload command
yourself**; Claude prepares everything and tells you what to run. If a token
leaks, delete it on MindProbe and make a new one.

## Use

Everything runs from the study's **assets folder** (the folder with the study's
HTML files). `upload.sh` below is the script in
`skills/mindprobe-upload/` of this repository; when you use it through Claude,
Claude gives you its full path.

| Command | What it does |
| --- | --- |
| `upload.sh setup STUDY_ID` | First time in a study folder: creates `.mindprobe_upload/settings.txt` (server, study ID, files never to upload) |
| `upload.sh status` | Lists new and changed files. Uploads nothing, needs no token |
| `upload.sh changed` | Shows the list, asks, then uploads those files |
| `upload.sh FILE ...` | Uploads just these files |
| `upload.sh all` | Uploads every study file again (safe, but slow with videos) |
| `upload.sh mark-uploaded [FILE ...]` | Notes files as already on the server without sending them |
| `upload.sh forget FILE ...` | Makes `changed` send these files again |

The study ID is the number on the study's page on MindProbe, not its name.

**On Windows**, the script runs in Git Bash. From PowerShell, start it
through Git Bash with the full paths, from the study's assets folder:

```powershell
& 'C:\Program Files\Git\bin\bash.exe' 'C:\full\path\to\upload.sh' changed
```

Use the `bin\bash.exe` in Git's folder, not `usr\bin\bash.exe`, which
doesn't find the tools the script needs. File names with non-English letters
(Hebrew, accents) upload under their correct names.

**What to commit to the study's repository:** `.mindprobe_upload/settings.txt`,
yes. `.mindprobe_upload/uploaded.txt` is this computer's own record, so add it
to `.gitignore`.

**Adding a new HTML page** to a study: uploading puts the file on the server,
but you still have to add the component to the study's component list in the
JATOS website.

## Rules worth knowing

- **Large studies can't be imported.** Import a copy without the videos (and
  without `.git`), then upload the videos with this.
- **Never import a .jzip again to update a study that is already on the
  server.** An import replaces the whole assets folder and deletes the files
  uploaded with this script. Importing is only for creating a study the first
  time.
- **Several people uploading to one study:** each computer remembers only what
  *it* uploaded. If your copy of the study is out of date, `changed` could send
  an older file over a newer one. Pull the latest version before uploading, and
  if `status` lists files you didn't change, stop and check.
- MindProbe's JATOS is at `https://jatos.mindprobe.eu` (not `www.`).
- `201` (new file) and `200` (replaced file) both mean success. `413` means the
  file is too large for the server. `401`/`403`: the token is wrong or expired,
  or you are not a member of the study. `404` on every file: wrong server
  address or study ID.

## Using it without Claude Code

Download `skills/mindprobe-upload/upload.sh`, make it executable
(`chmod +x upload.sh`), and run it from the study's assets folder as above.
The top of the file lists all the commands; run with no arguments, it does
the same as `status`.

## Licence

MIT, see `LICENSE`.
