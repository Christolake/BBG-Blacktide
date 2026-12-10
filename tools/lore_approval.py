#!/usr/bin/env python3
"""Offline Deeds approval using existing BST authorities. Never stores private keys."""
import argparse
import getpass
import json
import re
import time
from pathlib import Path

from bst_admin import modulus, sign
from bst_console_core import DOMAIN, policy_version, read_text, recovery_state, verify
from lore_companion import MAX, MAX_FEED, canonical, clean, envelope_out, exact_int

ROLES = ("gm", "rank1", "historian")
ID = r"[a-z0-9_-]{1,40}"


def policy_data(envelope, epoch, root, now):
    version = policy_version(envelope, epoch, root) - 1
    raw = envelope.split("\n", 3)[3]
    head, *rows = raw.splitlines()
    fields = head.split("|")
    issued, expires = int(fields[3]), int(fields[4])
    if not issued <= now < expires:
        raise ValueError("Policy is not currently valid.")
    delegates = {}
    for row in rows:
        ident, scope, guild, subject, start, end, key = row.split("|")
        if ident in delegates or not re.fullmatch(ID, ident):
            raise ValueError("Invalid or repeated delegation.")
        delegates[ident] = (scope, guild, subject, int(start), int(end), modulus(key))
    return version, expires, delegates


def approver_key(role, ident, delegates, root, now):
    if role == "gm" and ident == "root":
        return root
    if role not in ("rank1", "historian") or ident not in delegates:
        raise ValueError("No authorized approver.")
    scope, guild, subject, issued, expires, key = delegates[ident]
    if scope != "officer-roster" or guild != "blacktide" or not issued <= now < expires or key == root:
        raise ValueError("Delegate is not a current Blacktide officer authority.")
    return key


def parse_grant(envelope, epoch, root, version, now):
    sig, sep, raw = envelope.partition("\n")
    m = re.fullmatch(r"LOREGRANT2\|([^|]+)\|([0-9]+)\|([0-9]+)\|([0-9]+)\|([0-9]+)\|([0-9]+)\|([^|]+)", raw)
    if not sep or not m or m[1] != DOMAIN or m[2] != str(epoch) or m[3] != str(version) or not verify(raw, sig, root):
        raise ValueError("Invalid or outdated editorial grant.")
    serial, issued, expires = map(int, m.group(4, 5, 6))
    exact_int(serial, 1, 999999)
    if not issued <= now < expires <= issued + 90*86400:
        raise ValueError("Grant is not current.")
    roles = re.fullmatch(r"gm:root,rank1:("+ID+r"),historian:("+ID+r")", m[7])
    if not roles or roles[1] == roles[2]:
        raise ValueError("Revoked or invalid editorial roles.")
    return serial, {"gm":"root", "rank1":roles[1], "historian":roles[2]}


def review_draft(raw):
    # Author is an unverified claim from a manually delivered draft.
    fields = raw.split("|")
    if len(fields) != 5 or fields[0] != "DEEDS-DRAFT1":
        raise ValueError("Invalid local draft envelope.")
    author, created, title, story = fields[1:]
    if not created.isascii() or not created.isdecimal() or len(created)>12:
        raise ValueError("Invalid creation timestamp.")
    return {"claimed_author":clean(author, 120), "created":int(created),
            "title":clean(title,180), "story":clean(story,6000)}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--recovery", type=Path)
    sub = p.add_subparsers(dest="action", required=True)
    g = sub.add_parser("grant")
    g.add_argument("--serial",type=int,required=True)
    g.add_argument("--days",type=int,default=30)
    g.add_argument("--rank1")
    g.add_argument("--historian")
    g.add_argument("--revoke",action="store_true")
    a = sub.add_parser("approve")
    a.add_argument("--role",choices=ROLES,required=True)
    a.add_argument("--grant",type=Path,required=True)
    a.add_argument("--feed",type=Path,required=True)
    a.add_argument("--revision",type=int,required=True)
    a.add_argument("--previous",type=Path)
    a.add_argument("--draft",type=Path,help="Optional unsigned draft to review against the complete edition.")
    for cmd in (g,a):
        cmd.add_argument("--policy",type=Path,required=True)
        cmd.add_argument("--out",type=Path,required=True)
        cmd.add_argument("--clipboard-out",type=Path)
    args=p.parse_args()
    try:
        epoch,root=recovery_state(read_text(args.recovery,4096) if args.recovery else None)
        now=int(time.time())
        version,policy_expires,delegates=policy_data(read_text(args.policy,30000),epoch,root,now)
        if args.action=="grant":
            exact_int(args.serial,1,999999)
            exact_int(args.days,1,90)
            if args.revoke:
                if args.rank1 or args.historian:
                    raise ValueError("Revocation cannot assign roles.")
                roles="-"
            else:
                if not args.rank1 or not args.historian or args.rank1==args.historian:
                    raise ValueError("Two different existing delegate IDs required.")
                for role,ident in (("rank1",args.rank1),("historian",args.historian)):
                    approver_key(role,ident,delegates,root,now)
                    print(role,delegates[ident][2])
                roles=f"gm:root,rank1:{args.rank1},historian:{args.historian}"
            raw=f"LOREGRANT2|{DOMAIN}|{epoch}|{version}|{args.serial}|{now}|{min(policy_expires,now+args.days*86400)}|{roles}"
            print(raw)
            if input("Confirm Blacktide roles and increasing grant serial. Type SIGN: ")!="SIGN":
                return
            envelope=sign(raw,root,getpass.getpass("Existing GM private exponent: "))+"\n"+raw
        else:
            grant=read_text(args.grant,2048)
            serial,roles=parse_grant(grant,epoch,root,version,now)
            pub=approver_key(args.role,roles[args.role],delegates,root,now)
            feed=json.loads(read_text(args.feed,MAX_FEED))
            doc=canonical(feed,epoch,serial,args.revision)
            if args.draft:
                draft=review_draft(read_text(args.draft,6500))
                print("UNVERIFIED draft author:",draft["claimed_author"])
                print(draft["title"],draft["story"],sep="\n")
                if not any(clean(e["title"],180)==draft["title"] and clean(e["story"],6000)==draft["story"] for e in feed["deeds"]):
                    raise ValueError("Reviewed draft is not present verbatim in this edition.")
            if args.previous:
                old=read_text(args.previous,MAX)
                if not old.startswith(grant+"\n"):
                    raise ValueError("Previous edition must use the same current grant.")
                sig,sep,signed=old[len(grant)+1:].partition("\n")
                head,sep2,previous=signed.partition("\n")
                role=head.removeprefix("DEEDS-APPROVAL2|")
                if not sep or not sep2 or head!="DEEDS-APPROVAL2|"+role or role not in roles:
                    raise ValueError("Invalid previous approval.")
                h=previous.split("\n",1)[0].split("|")
                key=approver_key(role,roles[role],delegates,root,now)
                if len(h)!=5 or h[0] not in ("DEEDS1","DEEDS2") or h[1:4]!=[DOMAIN,str(epoch),str(serial)] or not h[4].isdigit() or int(h[4])+1!=args.revision or not verify(signed,sig,key):
                    raise ValueError("Previous edition not verified or revision not consecutive.")
            elif args.revision!=1:
                raise ValueError("Previous edition required after revision one.")
            signed="DEEDS-APPROVAL2|"+args.role+"\n"+doc
            if len((grant+"\n"+"0"*512+"\n"+signed).encode("utf-8"))>MAX:
                raise ValueError("Edition too large.")
            print(signed)
            if input("Approve this exact complete edition? Type SIGN: ")!="SIGN":
                return
            envelope=grant+"\n"+sign(signed,pub,getpass.getpass("Existing approver private exponent: "))+"\n"+signed
        envelope_out(args.out,envelope,args.clipboard_out)
    except (OSError,ValueError,KeyError,TypeError) as exc:
        p.exit(1,f"Approval refused: {exc}\n")


if __name__=="__main__":
    main()
