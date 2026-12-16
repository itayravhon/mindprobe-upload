#!/bin/bash
# Uploads a JATOS study's files to MindProbe (or any JATOS server), one file
# at a time, through the JATOS API. It remembers what it has uploaded, so it
# can upload only the files that are new or changed since then.
#
# Run it from the study's assets folder (the folder with the study's HTML
# files). That folder needs a settings file, made with "setup" below.
#
#   upload.sh setup STUDY_ID       create .mindprobe_upload/settings.txt
#   upload.sh status               list new and changed files (uploads nothing)
#   upload.sh changed              upload the new and changed files
#   upload.sh FILE [FILE ...]      upload just these files
#   upload.sh all                  upload every study file
#   upload.sh mark-uploaded [FILE ...]
#                                  note files as already on the server,
#                                  without uploading them (no FILE: all files)
#   upload.sh forget FILE [FILE ...]
#                                  forget that files were uploaded, so that
#                                  "changed" sends them again
#
# Add --yes to "changed" or "all" to skip the "Upload these files?" question.
#
# Needs bash, curl and shasum or sha1sum (macOS and Linux have them; on
# Windows, use Git Bash or WSL).
#
# Uploading needs your API token (MindProbe: your name at the top right >
# API tokens). Set it in your own terminal, never in a file and never in a
# chat:
#   export JATOS_TOKEN='paste-your-token-here'
#
# What the script remembers is in .mindprobe_upload/uploaded.txt: one line
# per file with a fingerprint of the file's contents (its SHA-1) and its path.
# A file counts as changed when its fingerprint differs from that line.
#
# Don't re-import a .jzip to update a study that is already on the server:
# an import replaces the whole assets folder, which deletes any files
# uploaded with this script (such as videos).

SETTINGS_DIR=".mindprobe_upload"
SETTINGS="$SETTINGS_DIR/settings.txt"
RECORD="$SETTINGS_DIR/uploaded.txt"
REPLY_FILE="${TMPDIR:-/tmp}/mindprobe_upload_reply.txt"

# ---------------------------------------------------------------- settings

if [ "$1" = "setup" ]; then
  if [ -z "$2" ]; then
    echo "Usage: upload.sh setup STUDY_ID   (the number on the study's page on the server)"
    exit 1
  fi
  if [ -f "$SETTINGS" ]; then
    echo "$SETTINGS already exists in this folder. Edit it instead."
    exit 1
  fi
  mkdir -p "$SETTINGS_DIR"
  cat > "$SETTINGS" <<EOF
# Settings for upload.sh (the mindprobe-upload skill).

# The JATOS server. MindProbe's JATOS is at jatos.mindprobe.eu (not www.).
server=https://jatos.mindprobe.eu

# The study's ID: the number shown on the study's page on the server.
study_id=$2

# Files that are never uploaded, one pattern per line ("*" matches anything,
# including "/"). Hidden files and folders (names starting with ".") are
# never uploaded either.
ignore=*.md
ignore=*.sh
ignore=*.txt
ignore=backup/*
ignore=*/backup/*
EOF
  touch "$RECORD"
  echo "Created $SETTINGS for study $2. Check its ignore list, then run: upload.sh status"
  exit 0
fi

if [ ! -f "$SETTINGS" ]; then
  echo "No $SETTINGS here. Run this from the study's assets folder,"
  echo "or set the folder up first with: upload.sh setup STUDY_ID"
  exit 1
fi

SERVER=$(grep '^server=' "$SETTINGS" | head -1 | cut -d= -f2-)
STUDY_ID=$(grep '^study_id=' "$SETTINGS" | head -1 | cut -d= -f2-)
IGNORE_PATTERNS=$(grep '^ignore=' "$SETTINGS" | cut -d= -f2-)
touch "$RECORD"

if [ -z "$SERVER" ] || [ -z "$STUDY_ID" ]; then
  echo "$SETTINGS needs a server= line and a study_id= line."
  exit 1
fi

# -------------------------------------------------------------- the files

# True if the path matches one of the ignore patterns.
is_ignored() {
  local pattern
  while IFS= read -r pattern; do
    [ -z "$pattern" ] && continue
    # The pattern is left unquoted on purpose, so that * works.
    case "$1" in $pattern) return 0 ;; esac
  done <<< "$IGNORE_PATTERNS"
  return 1
}

# The command that makes a file's fingerprint (SHA-1). macOS and most Linux
# have shasum; Git Bash on Windows may only have sha1sum. Both print
# "fingerprint  path", so the record looks the same either way.
if command -v shasum >/dev/null 2>&1; then
  SHA1_COMMAND="shasum -a 1"
elif command -v sha1sum >/dev/null 2>&1; then
  SHA1_COMMAND="sha1sum"
else
  echo "Can't find shasum or sha1sum, which this script needs to tell which files changed."
  echo "On Windows, run it in Git Bash or WSL."
  exit 1
fi

# Every study file, one path per line, without hidden or ignored files.
study_files() {
  find . -type f ! -path '*/.*' | sed 's|^\./||' | sort | while IFS= read -r path; do
    is_ignored "$path" || printf '%s\n' "$path"
  done
}

# "fingerprint  path" for each path given on standard input.
fingerprints() {
  tr '\n' '\0' | xargs -0 $SHA1_COMMAND 2>/dev/null
}

# Compares the study files with the record. Prints "new<TAB>path",
# "changed<TAB>path" and "gone<TAB>path" (on the server but not here).
compare_with_record() {
  study_files | fingerprints | awk -v record="$RECORD" '
    BEGIN {
      while ((getline line < record) > 0) {
        path = substr(line, 43); known[path] = substr(line, 1, 40)
      }
    }
    {
      path = substr($0, 43); hash = substr($0, 1, 40); seen[path] = 1
      if (!(path in known)) print "new\t" path
      else if (known[path] != hash) print "changed\t" path
    }
    END { for (path in known) if (!(path in seen)) print "gone\t" path }' | sort -t "$(printf '\t')" -k2
}

# Writes down the file's current fingerprint in the record, replacing any
# earlier line for it.
remember_uploaded() {
  local line
  line=$($SHA1_COMMAND "$1")
  awk -v path="$1" 'substr($0, 43) != path' "$RECORD" > "$RECORD.new"
  printf '%s\n' "$line" >> "$RECORD.new"
  mv "$RECORD.new" "$RECORD"
}

forget_uploaded() {
  awk -v path="$1" 'substr($0, 43) != path' "$RECORD" > "$RECORD.new"
  mv "$RECORD.new" "$RECORD"
}

# Refuses paths that point outside the study folder or don't exist.
check_study_file() {
  case "$1" in
    /*|*..*|.*|*/.*) echo "Not a study file: $1"; return 1 ;;
  esac
  if [ ! -f "$1" ]; then echo "No such file: $1"; return 1; fi
  return 0
}

# ---------------------------------------------------------------- uploading

check_server() {
  if [ -z "$JATOS_TOKEN" ]; then
    echo "JATOS_TOKEN is not set. In this terminal, run:"
    echo "  export JATOS_TOKEN='paste-your-token-here'"
    echo "(MindProbe: your name at the top right > API tokens.)"
    exit 1
  fi
  local code
  code=$(curl --silent --output "$REPLY_FILE" --write-out "%{http_code}" \
    --header "Authorization: Bearer $JATOS_TOKEN" \
    "$SERVER/jatos/api/v1/studies/$STUDY_ID/assets/structure")
  if [ "$code" != "200" ]; then
    echo "The server refused (HTTP $code) when asked about study $STUDY_ID on $SERVER."
    echo "Its reply: $(head -c 300 "$REPLY_FILE")"
    echo "Check the token and the study_id in $SETTINGS."
    exit 1
  fi
}

# Sends one file. Up to 3 tries. The server answers 201 for a new file and
# 200 for a replaced one.
upload_one() {
  local path="$1" url_path code try
  url_path=$(printf '%s' "$path" | sed 's/ /%20/g')
  for try in 1 2 3; do
    code=$(curl --silent --output "$REPLY_FILE" --write-out "%{http_code}" \
      --header "Authorization: Bearer $JATOS_TOKEN" \
      --form "studyAssetsFile=@\"$path\"" \
      "$SERVER/jatos/api/v1/studies/$STUDY_ID/assets/$url_path")
    if [ "$code" = "200" ] || [ "$code" = "201" ]; then
      remember_uploaded "$path"
      echo "  uploaded"
      return 0
    fi
    if [ "$code" = "413" ]; then
      echo "  too large for the server (HTTP 413)"
      return 1
    fi
    echo "  try $try failed (HTTP $code): $(head -c 200 "$REPLY_FILE")"
    sleep 3
  done
  return 1
}

# Uploads the paths given on standard input, then lists any that failed.
upload_list() {
  local paths total=0 done_count=0 path
  paths=$(cat)
  [ -z "$paths" ] && { echo "Nothing to upload."; return 0; }
  total=$(printf '%s\n' "$paths" | wc -l | tr -d ' ')
  local failed=""
  while IFS= read -r path; do
    done_count=$((done_count + 1))
    echo "[$done_count/$total] $path"
    upload_one "$path" || failed="$failed$path"$'\n'
  done <<< "$paths"
  echo
  if [ -z "$failed" ]; then
    echo "Done: all $total files uploaded."
  else
    echo "These files did NOT upload:"
    printf '%s' "$failed" | sed 's/^/  /'
    echo "Run the same command again to retry them."
    return 1
  fi
}

ask_before_uploading() {
  [ "$ASSUME_YES" = "1" ] && return 0
  printf 'Upload these %s files to study %s on %s? [y/N] ' "$1" "$STUDY_ID" "$SERVER"
  local answer
  # Read the answer from the terminal (no terminal, e.g. in a script: no).
  { read -r answer < /dev/tty; } 2>/dev/null
  case "$answer" in y|Y|yes|Yes) return 0 ;; *) echo "Nothing uploaded."; exit 0 ;; esac
}

# ---------------------------------------------------------------- commands

ASSUME_YES=0
ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--yes" ]; then ASSUME_YES=1; else ARGS+=("$arg"); fi
done
COMMAND="${ARGS[0]:-status}"

case "$COMMAND" in
  status|changed)
    differences=$(compare_with_record)
    to_send=$(printf '%s\n' "$differences" | awk -F '\t' '$1 != "gone" && $2 != "" { print $2 }')
    gone=$(printf '%s\n' "$differences" | awk -F '\t' '$1 == "gone" { print $2 }')
    echo "Study $STUDY_ID on $SERVER"
    if [ -z "$to_send" ]; then
      echo "Nothing new or changed since the last upload."
    else
      echo "New or changed since the last upload:"
      printf '%s\n' "$differences" | awk -F '\t' '$1 != "gone" && $2 != "" { printf "  %-8s %s\n", $1, $2 }'
    fi
    if [ -n "$gone" ]; then
      echo "Uploaded before but no longer here (still on the server; delete them there if needed):"
      printf '%s\n' "$gone" | sed 's/^/  /'
    fi
    if [ "$COMMAND" = "changed" ] && [ -n "$to_send" ]; then
      echo
      ask_before_uploading "$(printf '%s\n' "$to_send" | wc -l | tr -d ' ')"
      check_server
      printf '%s\n' "$to_send" | upload_list
    fi
    ;;

  all)
    files=$(study_files)
    echo "Every study file: $(printf '%s\n' "$files" | wc -l | tr -d ' ') files."
    ask_before_uploading "$(printf '%s\n' "$files" | wc -l | tr -d ' ')"
    check_server
    printf '%s\n' "$files" | upload_list
    ;;

  mark-uploaded)
    if [ ${#ARGS[@]} -gt 1 ]; then
      for path in "${ARGS[@]:1}"; do
        check_study_file "$path" && remember_uploaded "$path" && echo "Noted as on the server: $path"
      done
    else
      study_files | fingerprints > "$RECORD"
      echo "Noted all $(wc -l < "$RECORD" | tr -d ' ') study files as already on the server."
    fi
    ;;

  forget)
    for path in "${ARGS[@]:1}"; do
      forget_uploaded "$path"
      echo "Forgotten (will count as new): $path"
    done
    ;;

  *)
    # Named files.
    list=""
    for path in "${ARGS[@]}"; do
      check_study_file "$path" || exit 1
      is_ignored "$path" && echo "Note: $path matches an ignore pattern, uploading it anyway."
      list="$list$path"$'\n'
    done
    check_server
    printf '%s' "$list" | upload_list
    ;;
esac
