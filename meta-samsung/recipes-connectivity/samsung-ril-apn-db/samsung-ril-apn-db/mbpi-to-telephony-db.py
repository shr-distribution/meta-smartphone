#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
#
# Write the APN table Samsung's libsec-ril reads, from mobile-broadband-provider-info.
#
# libsec-ril does not take APNs from the RIL client alone. It opens Android's
# /data/data/com.android.providers.telephony/databases/telephony.db itself and runs
#
#   SELECT _id,apn,type,<protocol|roaming_protocol>,user,password,authtype,carrier_enabled
#     FROM carriers WHERE (numeric="<mccmnc>" or numeric="<mccmnc>") [AND carrier_enabled=1]
#     [AND bearer=<n>]
#
# to find the APN to attach with. Under Halium there is no telephony provider to create that
# database, the query fails ("read Attach Apn from DB failed"), the RIL retries every second and
# turns every SETUP_DATA_CALL away with "Refresh apn is ongoing". This builds the table, with the
# columns of Android's own carriers table that the RIL reads.
#
# usage: mbpi-to-telephony-db.py serviceproviders.xml telephony.db

import sqlite3
import sys
import xml.etree.ElementTree as ET

SCHEMA = """CREATE TABLE carriers (_id INTEGER PRIMARY KEY, name TEXT, numeric TEXT, mcc TEXT,
  mnc TEXT, apn TEXT, user TEXT, password TEXT, authtype INTEGER DEFAULT -1, type TEXT,
  protocol TEXT DEFAULT IP, roaming_protocol TEXT DEFAULT IP, carrier_enabled INTEGER DEFAULT 1,
  bearer INTEGER DEFAULT 0, current INTEGER)"""

# mbpi usage -> Android APN type and the protocol to ask for. An APN without a usage element is
# an internet APN (oFono's provisioning reads it the same way); "wap" APNs are left out.
USAGE = {
    "internet": ("default,supl", "IPV4V6"),
    "mms": ("mms", "IP"),
}

# Android's authtype: -1 unset, 0 none, 1 PAP, 2 CHAP, 3 PAP or CHAP. Android's framework turns an
# unset one into PAP or CHAP when there is a user name, and none when not; the RIL reads the
# column itself, so do that here.
AUTH = {"pap": 1, "chap": 2}

# IMS APNs mbpi does not list. luneos-imsd brings up the IMS PDN over LTE itself, and the RIL only
# sets up a data call for an APN it finds in this table. Odido (204 16, shared by Ben) answers on
# the GSMA well-known "ims" APN with an IPv6-only PDN, so ask for IPV4V6 at home and roaming.
# (name, mcc, mnc, apn)
IMS = [
    ("Odido IMS", "204", "16", "ims"),
]


def text(el, tag):
    child = el.find(tag)
    return (child.text or "").strip() if child is not None and child.text else ""


def rows(root):
    # Per MCC/MNC, the provider mbpi marks primary first: the RIL attaches with the first default
    # APN it gets back, and an MVNO sharing the network code (Ben on Odido's 204 16) must not win.
    providers = []
    for country in root.iter("country"):
        for order, provider in enumerate(country.iter("provider")):
            primary = provider.get("primary") == "true"
            providers.append((not primary, order, provider))
    providers.sort(key=lambda p: (p[0], p[1]))

    for _, _, provider in providers:
        pname = text(provider, "name")
        gsm = provider.find("gsm")
        if gsm is None:
            continue
        ids = [(n.get("mcc", ""), n.get("mnc", "")) for n in gsm.findall("network-id")]
        for apn in gsm.findall("apn"):
            value = (apn.get("value") or "").strip()
            usage = apn.find("usage")
            kind = usage.get("type") if usage is not None else "internet"
            if not value or kind not in USAGE:
                continue
            atype, proto = USAGE[kind]
            auth = apn.find("authentication")
            user, password = text(apn, "username"), text(apn, "password")
            authtype = AUTH.get(auth.get("method", "") if auth is not None else "",
                                3 if user else 0)
            name = text(apn, "name") or pname
            for mcc, mnc in ids:
                if mcc.isdigit() and mnc.isdigit():
                    yield (name, mcc + mnc, mcc, mnc, value, user, password, authtype, atype,
                           proto)


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: mbpi-to-telephony-db.py serviceproviders.xml telephony.db")
    root = ET.parse(sys.argv[1]).getroot()
    db = sqlite3.connect(sys.argv[2])
    db.execute(SCHEMA)
    # Same row only once: mbpi repeats an APN under several plans.
    seen = set()
    for r in rows(root):
        if r[1:] in seen:
            continue
        seen.add(r[1:])
        db.execute("INSERT INTO carriers (name, numeric, mcc, mnc, apn, user, password, authtype,"
                   " type, protocol) VALUES (?,?,?,?,?,?,?,?,?,?)", r)
    for name, mcc, mnc, value in IMS:
        db.execute("INSERT INTO carriers (name, numeric, mcc, mnc, apn, user, password, authtype,"
                   " type, protocol, roaming_protocol) VALUES (?,?,?,?,?,'','',0,'ims',"
                   "'IPV4V6','IPV4V6')", (name, mcc + mnc, mcc, mnc, value))
    db.commit()
    count = db.execute("SELECT count(*) FROM carriers").fetchone()[0]
    db.close()
    if count == 0:
        sys.exit("no APNs found in " + sys.argv[1])
    print("%d APNs" % count)


if __name__ == "__main__":
    main()
