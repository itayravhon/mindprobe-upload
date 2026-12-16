---
name: mindprobe-upload
description: Put a JATOS study's changed files on MindProbe (jatos.mindprobe.eu) or another JATOS server, file by file through the JATOS API, uploading only what is new or changed since the last upload. Use when the user wants to upload, deploy, publish or "put on MindProbe" a study or a change to one (code, videos, audio, images), asks what still needs uploading, sets up a new study on MindProbe, or hits "413 Request Entity Too Large" importing a study.
---

# Uploading a JATOS study to MindProbe

The script `upload.sh` in this skill's folder does the uploading. Its full
path is the "Base directory for this skill" shown when this skill loads,
followed by `/upload.sh` (where that is depends on how the skill was
installed, so never guess it). Below, `upload.sh` means that full path;
always write the full path in commands you give the user. It is run
from the study's **assets folder** (the folder holding the study's HTML
files) and keeps its settings and memory in `.mindprobe_upload/` there:

- `settings.txt`: server, study ID, and patterns of files never uploaded
  (docs, scripts, backups...). Commit it with the study.
- `uploaded.txt`: a fingerprint of every file as it was last uploaded. A file
  whose contents differ from its fingerprint counts as changed. It describes
  what the server has, from this computer's point of view.

The script's commands are listed in the header at the top of the file. Run
with no arguments, it does the same as `status`.

## Rules

- **The API token is the user's secret.** Uploading needs `JATOS_TOKEN`, which
  the user sets in their own terminal (`export JATOS_TOKEN='...'`, or in
  PowerShell `$env:JATOS_TOKEN = '...'`; MindProbe:
  their name at the top right > API tokens). Never ask for it, never write it
  in a file or a command you run, never repeat it. If the user pastes it into
  the chat, tell them to revoke it on the server and create a new one.
  Because of this, **the user runs the uploading commands**; you run only
  `status`, `setup`, `mark-uploaded` and `forget`, which need no token.
- **Never re-import a .jzip to update a study already on the server.** An
  import replaces the whole assets folder, deleting files uploaded with the
  script (such as videos). Importing is only for creating the study the
  first time.
- MindProbe's JATOS is **https://jatos.mindprobe.eu**, not www.mindprobe.eu
  (whose /jatos paths answer 404). The study ID is the number on the
  study's page there, not its name.
- The server answers **201** for a new file and **200** for a replaced one;
  both are success. **413** means the file is too large for the server.
- Deleting a study on the server deletes its uploaded files, results and
  settings with it.
- **When several people upload to the same study**, each computer keeps its
  own record of what it uploaded, and the script compares the files on this
  computer with that record, not with the server. Someone whose copy is out
  of date could therefore send an older file over a newer one. Before
  uploading, make sure this copy of the study is up to date (for a git
  repository: pull first, and check `git status` for unfinished work). If
  `upload.sh status` lists files the user didn't change, that is a sign their
  copy differs from what someone else uploaded: stop and ask.
- The script needs `bash`, `curl` and `shasum` or `sha1sum` (macOS and Linux
  have them). On Windows, see the next section.

## On Windows

The script runs in Git Bash (it comes with Git for Windows). Your own Bash
tool on Windows is Git Bash, so you run `status`, `setup`, `mark-uploaded`
and `forget` as on any other computer.

The user's terminal, though, is usually PowerShell. There `export` doesn't
work, and plain `bash` is often missing or is a different program (WSL's).
So wherever this skill says to give the user a command, give these instead,
each in its own fenced `powershell` block, to run from the assets folder:

- the token (the user fills it in; you never do):
  `$env:JATOS_TOKEN = 'paste-your-token-here'`
- the upload:
  `& 'C:\Program Files\Git\bin\bash.exe' '<full path to upload.sh>' changed`

Before giving the second command, check that Git Bash is where it says:
in PowerShell, `(Get-Command git).Source` shows Git's folder (it ends in
`Git\cmd\git.exe`), and Git Bash is `bin\bash.exe` in that same `Git`
folder. Don't use `usr\bin\bash.exe`: started from PowerShell it uses
Windows's own `find` and `curl` and the script fails.

File names with non-English letters (Hebrew, accents) upload correctly on
Windows too. Line endings in `settings.txt` don't matter.

## Uploading changes (the usual case)

1. Go to the study's assets folder. If `.mindprobe_upload/settings.txt` is
   missing, set the study up first (see below).
2. Run `upload.sh status` yourself and show the user the list in plain
   words. Look at it critically: a file listed there that the user didn't
   mean to change, or a document or test file that shouldn't go to
   participants, should be fixed in the ignore list or left out.
3. Before anything goes up, check the project's own habits, for example: is
   the work committed, is a page's build/version id updated when its code
   changed, does the project keep a decisions log that needs an entry? Ask
   about anything that isn't done rather than doing it silently.
4. Give the user the command to run in their own terminal, from the assets
   folder, as one fenced bash block:
   `<full path to upload.sh> changed`, with the real path filled in (on
   Windows, the PowerShell form from "On Windows" above).
   It shows the list and asks before sending. If the token isn't set in that
   terminal, it says how to set it.
5. Afterwards, read the output if you can (for example from the app's
   terminal panel) or ask the user to paste it **without** the line that
   sets the token.
   "Done: all N files uploaded." is success; otherwise the failed files are
   listed, and running the same command again retries only those. Then run
   `upload.sh status` again: it should say nothing is left.
6. Suggest a test run of the study on the server, since a local test doesn't
   cover the server's speed or settings.

To send particular files only: `upload.sh path/one.html path/two.mp4`.

## Setting up a study

**New study, not yet on the server:**
1. Export the study from the local JATOS as a .jzip. If it is too large for
   the server (MindProbe refuses large imports with 413), make a copy
   without the big media and without `.git`: unzip it, delete those folders
   from the assets folder inside, and zip it again (the .jas file and the
   assets folder at the top level). The user imports that on the server.
2. In the assets folder: `upload.sh setup STUDY_ID`, then check the ignore
   list in `settings.txt` against the folder's contents (`upload.sh status`
   lists every file it would send).
3. Note what the import already put on the server:
   `upload.sh mark-uploaded` (no file names) notes every current file as
   uploaded; then `upload.sh forget` the media files the import left out,
   so that the user's first `upload.sh changed` sends exactly those.

**Study already on the server, script used for the first time:** the record
should describe what the server has now. Work it out with the user, for
example from the exported .jzip they imported (compare its files with the
folder) and from earlier upload logs, then use `mark-uploaded` for files
known to be on the server as they are here, and leave out (or `forget`) the
rest. When unsure about a file, leave it out: sending it again is harmless,
missing it is not. `upload.sh all` re-sends everything, which is always
safe but slow for large media.

## If something goes wrong

- **404 on every file:** wrong server address or a study name instead of
  its number in `settings.txt`.
- **401/403:** the token is wrong, expired or revoked, or the user's account
  is not a member of the study.
- **"No answer from the server":** the request never got a reply; the text
  after it is curl's own error (no connection, wrong server name, a file
  that couldn't be read).
- **The study on the server looks old after an upload:** the browser may
  have cached the page; reload it with the cache cleared, or start a new
  study run.
