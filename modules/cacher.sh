#!/bin/bash

if [ $# -lt 6 ] || [ $# -gt 9 ]; then
  echo "usage: $0 <merged-pool> <cache-drive> <slow-pool> <days-old> <size> <(forcecache|directories)> [<(nocache|directories)>] [<percent>] [<mirror-dir>]"
  echo "  forcecache: stay on the cache: never copied from the pool, never removed from the cache"
  echo "  nocache:    stay off the cache: never copied from the pool, and removed from the cache (it was copied to the pool first)"
  echo "  percent:    how much of the cache drive the cached files may use (default 50)"
  echo "  mirror-dir: top-level directory whose copy on the pool is kept identical (files deleted on the cache are deleted there too)"
  exit 1
fi

#set -e # enable errexit option
MERGE="${1%/}"
CACHE="${2%/}"
SLOW="${3%/}"
DAYS="${4}"
SIZE="${5}"
FORCECACHE="${6}"         # pinned: stays on the cache
NOCACHE="${7:-(__none__)}"    # nocache: stays off the cache (default: matches nothing)
PERCENT="${8:-50}"
MIRROR="${9:-}"

# 0 = all fine, 1 = something failed (the run went on, nothing unsafe was deleted),
# 2 = stopped before doing anything because a drive is not mounted
STATUS=0

#never run with a missing drive: the copy would land in an empty folder on the system disk
for dir in "${MERGE}" "${CACHE}" "${SLOW}"; do
  if ! mountpoint -q "${dir}"; then
    echo "ERROR: ${dir} is not mounted, stopping here"
    exit 2
  fi
done

#copy from CACHE to SLOW: for backup and clean start
start=`date +%s`
echo "[$(date '+%T')] Starting backup copy: ${CACHE} -> ${SLOW}"
rsync -uaxHAXES --info=stats1 ${MIRROR:+--exclude="/${MIRROR}/"} "${CACHE}/" "${SLOW}/" || { echo "ERROR: backup copy failed (rsync exit code $?)"; STATUS=1; }

#the mirror directory gets an exact copy, including deletions: leftover old database files next
#to newer ones would make a restore unreliable. Never mirror an empty or missing directory.
if [ -n "${MIRROR}" ]
then
  if [ -n "$(ls -A "${CACHE}/${MIRROR}" 2>/dev/null)" ]
  then
    echo "[$(date '+%T')] Mirroring ${CACHE}/${MIRROR} -> ${SLOW}/${MIRROR}"
    rsync -axHAXES --delete --stats "${CACHE}/${MIRROR}/" "${SLOW}/${MIRROR}/" || { echo "ERROR: mirror copy failed (rsync exit code $?)"; STATUS=1; }
  else
    echo "ERROR: ${CACHE}/${MIRROR} is empty or missing, not mirrored"
    STATUS=1
  fi
fi
echo "[$(date '+%T')] Backup copy done in $(($(date +%s)-start)) seconds"
echo

#find all files from merge that have been accessed recently and are over/under certain size limit
start=`date +%s`
echo "[$(date '+%T')] Scanning ${MERGE} for candidate files..."
SMALL=$(find "${MERGE}" -regextype posix-extended -type d -regex "${MERGE}/(${FORCECACHE}|${NOCACHE})" -prune -o -type f -atime -"${DAYS}" -size -"${SIZE}" -printf '%A@ %s %P\n')
LARGE=$(find "${MERGE}" -regextype posix-extended -type d -regex "${MERGE}/(${FORCECACHE}|${NOCACHE})" -prune -o -type f -atime -"${DAYS}" ! -size -"${SIZE}" -printf '%A@ %s %P\n')

#sort lists numerically according to first column (time) and reverse and combine the 2 lists
#All is now sorted by most recent SMALL files and then most recent LARGE files
SMALL=$( echo "${SMALL}" | sort -k1 -n -r )
LARGE=$( echo "${LARGE}" | sort -k1 -n -r )
ALL="${SMALL}
${LARGE}"

#calculate how many bytes PERCENT of the CACHE drive are
LIMIT=$( echo $(df --output=size "${CACHE}" | grep -v 1K)"*1024*${PERCENT}/100" | bc )

#create list of files TOCOPYP which total less than the LIMIT
TOCOPYP=$( echo "${ALL}" | awk -vl="$LIMIT" '{ t+=$2; if(t<l){print $0;} }' | awk NF )
#create list of only file paths
TOCOPY=$( echo "${TOCOPYP}" | cut -d' ' -f3- )

#find files already on the cache (excluding the same dirs excluded from caching, so their contents are never deletion candidates)
EXIST=$( find "${CACHE}" -regextype posix-extended -type d -regex "${CACHE}/${FORCECACHE}" -prune -o -type f -printf '%P\n')
#create list of files on the cache to be removed
TOREM=$( comm -23 <(echo "${EXIST}" | sort ) <(echo "${TOCOPY}" | sort) | awk NF )
echo "[$(date '+%T')] File list built in $(($(date +%s)-start)) seconds"
echo

#remove files from cache, but ONLY those with an identical copy (same size and modification time)
#on SLOW. Anything else stays on the cache and is reported.
if [ ! -z "$TOREM" ]
then
  SAFE=$( comm -12 \
    <(cd "${CACHE}" && echo "${TOREM}" | xargs -d '\n' stat -c '%s %Y %n' -- | sort) \
    <(cd "${SLOW}" && echo "${TOREM}" | xargs -d '\n' stat -c '%s %Y %n' -- 2>/dev/null | sort) | cut -d' ' -f3- )
  UNSAFE=$( comm -23 <(echo "${TOREM}" | sort) <(echo "${SAFE}" | sort) | awk NF )
  if [ ! -z "$SAFE" ]
  then
    echo "[$(date '+%T')] Removing $(echo "$SAFE" | wc -l) stale files from cache:"
    echo "${SAFE}"
    (cd "${CACHE}" && echo "${SAFE}" | xargs -d '\n' rm -f --) || { echo "ERROR: some files could not be removed from the cache"; STATUS=1; }
  fi
  if [ ! -z "$UNSAFE" ]
  then
    echo "ERROR: kept $(echo "$UNSAFE" | wc -l) files on the cache, ${SLOW} has no identical copy:"
    echo "${UNSAFE}"
    STATUS=1
  fi
  echo
fi

#rsync files in the list from SLOW to CACHE: only update if newer, preserve file properties
start=`date +%s`
echo "[$(date '+%T')] Caching $(echo "$TOCOPY" | wc -l) files from ${SLOW} -> ${CACHE}:"
echo
echo "${TOCOPY}" | rsync -uaxHAXES --info=stats1 --files-from=- "${SLOW}" "${CACHE}" || { echo "ERROR: cache-fill copy failed (rsync exit code $?)"; STATUS=1; }
echo "[$(date '+%T')] Cache-fill copy done in $(($(date +%s)-start)) seconds"
echo

#print info (counts only the selected files, not the forcecache directories)
human() { numfmt --to=iec --format="%.1f"; }
sum() { awk '{t+=$2} END{printf "%.0f\n",t}'; }
LARGESEL=$( comm -12 <(echo "${LARGE}" | sort) <(echo "${TOCOPYP}" | sort) )
echo "[$(date '+%T')] Summary:"
echo "recently used: $(echo "${SMALL}" | awk NF | wc -l) small files ($(echo "${SMALL}" | sum | human)B), $(echo "${LARGE}" | awk NF | wc -l) large files ($(echo "${LARGE}" | sum | human)B)"
echo "cached:        $(echo "${TOCOPYP}" | awk NF | wc -l) files ($(echo "${TOCOPYP}" | sum | human)B of $(echo "${LIMIT}" | human)B allowed), $(echo "${LARGESEL}" | awk NF | wc -l) of them large"
echo "${CACHE} is at $(df --output=pcent "${CACHE}" | tail -1 | tr -d ' ')"

exit $STATUS
