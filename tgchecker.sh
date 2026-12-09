#!/bin/bash

# Quick and dirty way to periodically check public telegram channel's preview URL 
# and throw a notification on new posts.
#
# Can send desktop notifications via libnotify
# and perform text-to-speech conversion via python3-gtts and ffmpeg.
#
# No telegram account or api_id required.

function tchelp {
    echo "Usage: tgchecker.sh [OPTIONS] https://t.me/s/channel_name"
    echo "Options:"
    echo "	-t, --timeout <sec>      Timeout between checks, seconds [default: 30]"
    echo "	-n, --notify             Throw desktop notification"
    echo "	-v, --voice              Perform text-to-speech conversion"
    echo "	-l, --lang <lang>        IETF language tag. Language to speak in. [default: en]"
    echo "	-i, --intro <text>       Prepend a message to be voiced before main text"
    echo "	-m, --maxlength <words>  Limit the text-to-speech length [default: unlimited]"
    echo "	-c, --cut <text>         Append a message to be voiced if long text was truncated"
    echo "	-f, --filter <regex>     Show only posts that match pattern, e.g., 'search1\|search2'"
    echo "	-e, --exclude <regex>    Exclude posts that match pattern, e.g., 'exclude1\|exclude2'"
    echo "	-s, --sed <pattern>      Custom sed pattern, e.g., 's/search/replace/g'"
    echo "	-h, --help               Show this help"
    exit 1
}


OPTIONS=$(getopt -o ht:nvl:i:m:c:f:e:s: --long help,timeout:,notify,voice,lang:,intro:,maxlength:,cut:,filter:,exclude:,sed: -- "$@")

eval set -- $OPTIONS

while true; do
	case "$1" in
		-h|--help) HELP=1 ;;
		-t|--timeout) TIMEOUT="$2" ; shift ;;
		-n|--notify) NOTIFY=1 ;;
		-v|--voice) VOICE=1 ;;
		-l|--lang) TCLANG="$2" ; shift ;;
		-i|--intro) INTRO="$2" ; shift ;;
		-m|--maxlength) MAXLENGTH="$2" ; shift ;;
		-c|--cut) CUT="$2" ; shift ;;
		-f|--filter) FILTER="$2" ; shift ;;
		-e|--exclude) EXCLUDE="$2" ; shift ;;
		-s|--sed) SED="$2" ; shift ;;
		--)        shift ; break ;;
		*)         echo "unknown option: $1" ; exit 1 ;;
	esac
	shift
done

if [ ! "$1" ] || [ $HELP ]; then
	tchelp
fi

if [ ! "$TIMEOUT" ]; then
	TIMEOUT=30
fi

if [ ! "$TCLANG" ]; then
	TCLANG="en"
fi

if [ ! "$INTRO" ]; then
	INTRO=""
fi

if [ ! "$MAXLENGTH" ]; then
	MAXLENGTH=0
fi

if [ ! "$CUT" ]; then
	CUT="(cut)"
fi

if [ ! "$FILTER" ]; then
	FILTER=""
fi

if [ ! "$EXCLUDE" ]; then
	EXCLUDE="*"
fi

if [ ! "$SED" ]; then
	SED=""
fi

name=$(echo $1 | sed 's/^.*\///g')

file_mp3="/var/tmp/tgchecker_$name.mp3"
file_txt="/var/tmp/tgchecker_$name.txt"

if ! test -e $file_txt; then
	touch $file_txt
fi

old=$(cat $file_txt)

while true; do

	new=$(curl -s $1 | 
			grep 'tgme_widget_message_text' | 
			grep -i "$FILTER" | 
			grep -iv "$EXCLUDE" | 
			tail -n 5 | 
			sed -e 's/<[^>]*>/ /g; s/  */ /g; s/^ //g; s/@.*//g;' \
				-e 's/&#33;/!/g; s/&lt;/</g; s/&gt;/>/g; s/&amp;/&/g; s/&quot;/"/g; s/&#39;/'\''/g; s/&nbsp;/ /g;' \
				-e "$SED")

	diff=$(diff -U0 <(echo "$old") <(echo "$new") | grep ^+ | grep -v ^+++ | sed s/.//)

	if [ ! -z "$new" ]; then
		old=$new;
		echo "$old" > $file_txt
	fi

	if [ ! -z "$diff" ]; then
		echo ""
		echo `date +%H:%M`
		echo "$diff"

		if [ $VOICE ] && \
			command -v gtts-cli >/dev/null 2>&1 && \
			command -v ffplay >/dev/null 2>&1;
		then
			if [[ $MAXLENGTH -gt 0 &&  $(wc -w <<< "$diff") -gt $MAXLENGTH ]]; then
				text="$INTRO `(echo $diff | cut -d' ' -f1-$MAXLENGTH)` $CUT"
			else
				text="$INTRO $diff"
			fi
		    gtts-cli -l $TCLANG "$text" -o $file_mp3 --nocheck
			ffplay $file_mp3 -nodisp -autoexit >/dev/null 2>&1 &
		fi

		if [ $NOTIFY ] && \
			command -v notify-send >/dev/null 2>&1; 
		then
			notify-send -e -a "tgchecker" "$INTRO " "$diff" &
		fi
	fi

	sleep "$TIMEOUT"s
done
