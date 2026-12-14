#!/bin/bash

if [ $# != 6 ]; then
  echo "usage: $0 <merged-pool> <cache-drive> <slow-pool> <days-old> <size> <(excluded|directories)>"
  exit 1
fi

#set -e # enable errexit option
MERGE="${1%/}"
CACHE="${2%/}"
SLOW="${3%/}"
DAYS="${4}"
SIZE="${5}"
EXCLUDES="${6}"

#copy from CACHE to SLOW: for backup and clean start
start=`date +%s`
echo "[$(date '+%T')] Starting backup copy: ${CACHE} -> ${SLOW}"
rsync -uaxHAXES --partial --info=progress2,name1 "${CACHE}/" "${SLOW}/"
echo "[$(date '+%T')] Backup copy done in $(($(date +%s)-start)) seconds"
echo

#find all files from merge that have been accessed recently and are over/under certain size limit
start=`date +%s`
echo "[$(date '+%T')] Scanning ${MERGE} for candidate files..."
SMALL=$(find "${MERGE}" -regextype posix-extended -type d -regex "${MERGE}/${EXCLUDES}" -prune -o -type f -atime -"${DAYS}" -size -"${SIZE}" -printf '%A@ %s %P\n')
LARGE=$(find "${MERGE}" -regextype posix-extended -type d -regex "${MERGE}/${EXCLUDES}" -prune -o -type f -atime -"${DAYS}" -size +"${SIZE}" -printf '%A@ %s %P\n')

#sort lists numerically according to first column (time) and reverse and combine the 2 lists
#All is now sorted by most recent SMALL files and then most recent LARGE files
SMALL=$( echo "${SMALL}" | sort -k1 -n -r )
LARGE=$( echo "${LARGE}" | sort -k1 -n -r )
ALL="${SMALL}
${LARGE}"

#calculate the 50% LIMIT of the CACHE drive in bytes
LIMIT=$( echo $(df --output=size "${CACHE}" | grep -v 1K)"*1024*50/100" | bc )

#create list of files TOCOPYP which total less than the LIMIT
TOCOPYP=$( echo "${ALL}" | awk -vl="$LIMIT" '{ t+=$2; if(t<l){print $0;} }' | awk NF )
#create list of only file paths
TOCOPY=$( echo "${TOCOPYP}" | cut -d' ' -f3- )

#find files already on the cache (excluding the same dirs excluded from caching, so their contents are never deletion candidates)
EXIST=$( find "${CACHE}" -regextype posix-extended -type d -regex "${CACHE}/${EXCLUDES}" -prune -o -type f -printf '%P\n')
#create list of files on the cache to be removed
TOREM=$( comm -23 <(echo "${EXIST}" | sort ) <(echo "${TOCOPY}" | sort) | awk NF )
echo "[$(date '+%T')] File list built in $(($(date +%s)-start)) seconds"
echo $(echo "${SMALL}" | wc -l) "small files need" $(echo "${SMALL}" | awk '{t+=$2} END{printf "%.0f",t}' | numfmt --to=iec --format="%.2f")"B to cache"
echo

#remove files from cache
if [ ! -z "$TOREM" ]
then
  echo "[$(date '+%T')] Removing $(echo "$TOREM" | wc -l) stale files from cache:"
  echo "${TOREM}"
  cd $CACHE
  while IFS= read -r file ; do rm "$file" ; done <<< "$TOREM"
  echo
fi

#rsync files in the list from SLOW to CACHE: quiet,only update if newer, preserve file properties, show progress
start=`date +%s`
echo "[$(date '+%T')] Caching $(echo "$TOCOPY" | wc -l) files from ${SLOW} -> ${CACHE}:"
echo "${TOCOPY}"
echo
echo "${TOCOPY}" | rsync -uaxHAXES --partial --info=progress2,name1 --files-from=- $SLOW $CACHE
echo "[$(date '+%T')] Cache-fill copy done in $(($(date +%s)-start)) seconds"
echo

#print info
echo "[$(date '+%T')] Summary:"
echo $(find $CACHE -type f | wc -l ) "of" $(echo "${TOCOPY}" | wc -l) "files are now cached"
echo $(find $CACHE -type f -printf "%s\n" | awk '{t+=$0} END{printf "%.0f",t}') "of" $(echo "${TOCOPYP}" | awk '{t+=$2} END{printf "%.0f",t}') "bytes cached"
echo "limit was ${LIMIT}"
echo "$CACHE is at" $(df --output=pcent /mnt/cache | grep -v Use)
