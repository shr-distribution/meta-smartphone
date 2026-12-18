# The HP TouchPad has a real, illuminated hardware Home button - not the unlit
# capacitive navigation row that the cardshell's "auto" hardwareNavigationKeys
# default is written for (auto enables Back/Home/Menu only when a hardware
# keyboard is present, since on such phones the keys were never used). On the
# TouchPad that default leaves the Home button dead, so switch the default to
# "on" for this machine only. Users can still change it in Tweaks; a value they
# have already stored is kept (the tweaks service seeds this only when unset).
#
# Done as a post-install edit of the one value rather than a second preferences
# file, because the tweaks service merges every *.json in its preferences dir by
# appending, so a second file defining the same key would duplicate the catalog
# entry. The key lives in luna-next-cardshell's files/tweaks/luna-next-cardshell.json,
# installed by the webos_tweaks class into ${webos_tweaksdir}.

do_install:append:tenderloin-halium() {
    json="${D}${webos_tweaksdir}/luna-next-cardshell.json"

    # Flip only the main default (the first "value" after the key, before its
    # "choices" list); the "auto" inside choices is left alone.
    sed -i -e '/"key": *"hardwareNavigationKeys"/,/"value":/ s/"value": *"auto"/"value": "on"/' "$json"

    # Fail the build if that did not take (the JSON shape changed upstream),
    # rather than shipping a silently-unchanged default.
    if ! sed -n '/"key": *"hardwareNavigationKeys"/,/"choices"/p' "$json" | grep -q '"value": *"on"'; then
        bbfatal "tenderloin: could not set hardwareNavigationKeys default to 'on' in $json"
    fi
}
