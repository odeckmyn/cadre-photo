#!/bin/zsh
# Run every night by ~/Applications/CadrePhotoSync.app (see install_launchd.sh).
# Settings go in config.sh, next to this file (copy config.example.sh): the app does
# not need to be rebuilt after a change.

DIR="${0:A:h}"
PERSON=""               # name in Photos › People; empty: fill the album by hand
ALBUM="Cadre Photo"     # album the photos are drawn from
COUNT=50                # photos per daily set
SIZE=2160               # longest side in pixels (iPad 9: 2160×1620)
HOME_COUNTRY="FR"       # places in this country show no country name
[[ -f "$DIR/config.sh" ]] && source "$DIR/config.sh"

if [[ -n "$PERSON" ]]; then
  /usr/bin/python3 "$DIR/sync_album.py" --person "$PERSON" --album "$ALBUM"
  /usr/bin/python3 "$DIR/export_daily.py" --album "$ALBUM" --person "$PERSON" \
    --count "$COUNT" --size "$SIZE" --home-country "$HOME_COUNTRY"
else
  /usr/bin/python3 "$DIR/export_daily.py" --album "$ALBUM" \
    --count "$COUNT" --size "$SIZE" --home-country "$HOME_COUNTRY"
fi
